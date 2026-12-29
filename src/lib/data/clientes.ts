import "server-only";
import type { SupabaseClient } from "@supabase/supabase-js";
import { createAdminClient } from "../supabase/admin";
import { setoresValidos, type Setor } from "../setores";
import { criarUsuarioComConvite } from "./usuarios";

// Clientes da plataforma (cada um é uma linha de `empresas`). Usa a chave do servidor, porque a RLS só mostra a
// cada usuário a própria empresa: quem chama precisa ter passado por garantirAcesso("/admin/clientes") ou exigirDono().

export type Cliente = {
  id: string;
  nome: string;
  documento: string;
  email: string;
  telefone: string;
  ativa: boolean;
  sitePublico: boolean;
  setores: Setor[];
  criadoEm: string;
  administradores: { id: string; nome: string; ultimoAcesso?: string }[];
};

type Linha = {
  id: string; nome_fantasia: string; cnpj: string | null; email: string; telefone: string; ativa: boolean;
  site_publico: boolean; setores: string[]; created_at: string;
  perfis: { id: string; nome: string; papel: string; ultimo_acesso: string | null }[];
};

const banco = () => createAdminClient() as unknown as SupabaseClient;
const SELECT = "id, nome_fantasia, cnpj, email, telefone, ativa, site_publico, setores, created_at, perfis(id, nome, papel, ultimo_acesso)";

const mapCliente = (e: Linha): Cliente => ({
  id: e.id,
  nome: e.nome_fantasia,
  documento: e.cnpj ?? "",
  email: e.email,
  telefone: e.telefone,
  ativa: e.ativa,
  sitePublico: e.site_publico,
  setores: setoresValidos(e.setores),
  criadoEm: e.created_at,
  administradores: e.perfis.filter((p) => p.papel === "ADMIN").map((p) => ({ id: p.id, nome: p.nome, ultimoAcesso: p.ultimo_acesso ?? undefined })),
});

export async function clientes(): Promise<Cliente[]> {
  const { data, error } = await banco().from("empresas").select(SELECT).order("created_at");
  if (error) throw new Error(`Não foi possível listar os clientes: ${error.message}`);
  return (data as unknown as Linha[]).map(mapCliente);
}

export async function cliente(id: string): Promise<Cliente | null> {
  const { data } = await banco().from("empresas").select(SELECT).eq("id", id).maybeSingle();
  return data ? mapCliente(data as unknown as Linha) : null;
}

type Dados = { nome: string; documento: string; email: string; telefone: string; setores: string[] };

function campos(d: Dados) {
  const nome = d.nome.trim();
  const email = d.email.trim().toLowerCase();
  const setores = setoresValidos(d.setores);
  if (nome.length < 3) return { erro: "Informe o nome do cliente." };
  if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) return { erro: "E-mail inválido." };
  if (!setores.length) return { erro: "Escolha ao menos um setor." };
  return { campos: { nome_fantasia: nome, cnpj: d.documento.trim() || null, email, telefone: d.telefone.trim(), setores } };
}

const mensagem = (e: { code?: string; message: string }) => (e.code === "23505" ? "Já existe um cliente com este CPF/CNPJ." : e.message);

export async function criarCliente(d: Dados & { responsavel: string }) {
  const c = campos(d);
  if (c.erro !== undefined) return { ok: false as const, erro: c.erro };
  if (d.responsavel.trim().length < 3) return { ok: false as const, erro: "Informe o nome do responsável." };
  const { data, error } = await banco().from("empresas").insert({ ...c.campos, razao_social: c.campos.nome_fantasia }).select("id").single();
  if (error) return { ok: false as const, erro: mensagem(error) };
  const u = await criarUsuarioComConvite({
    nome: d.responsavel, email: c.campos.email, papel: "ADMIN", linhasPermitidas: [], telefone: c.campos.telefone, empresaId: data.id,
  });
  if (!u.ok) {
    // Sem administrador ninguém entraria: desfaz a empresa criada agora há pouco (ainda vazia)
    await banco().from("empresas").delete().eq("id", data.id);
    return { ok: false as const, erro: u.erro };
  }
  return { ok: true as const, id: data.id as string, linkAtivacao: u.data.linkAtivacao };
}

export async function atualizarCliente(id: string, d: Dados) {
  const c = campos(d);
  if (c.erro !== undefined) return { ok: false as const, erro: c.erro };
  const { data, error } = await banco().from("empresas").update(c.campos).eq("id", id).select("id");
  if (error) return { ok: false as const, erro: mensagem(error) };
  return data.length ? { ok: true as const } : { ok: false as const, erro: "Cliente não encontrado." };
}

export async function alterarSituacaoCliente(id: string, ativa: boolean) {
  const { data, error } = await banco().from("empresas").update({ ativa }).eq("id", id).select("id");
  if (error) return { ok: false as const, erro: error.message };
  return data.length ? { ok: true as const } : { ok: false as const, erro: "Cliente não encontrado." };
}
