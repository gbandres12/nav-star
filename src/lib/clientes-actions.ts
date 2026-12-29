"use server";

import { revalidatePath } from "next/cache";
import type { Estado } from "./admin-actions";
import { invalidarCatalogo } from "./cache";
import { alterarSituacaoCliente, atualizarCliente, criarCliente } from "./data/clientes";
import { reenviarConvite } from "./data/usuarios";
import { exigirDono } from "./sessao";

function ler(form: FormData) {
  const s = (k: string) => String(form.get(k) ?? "").trim();
  return { nome: s("nome"), documento: s("documento"), email: s("email"), telefone: s("telefone"), setores: form.getAll("setor").map(String), responsavel: s("responsavel") };
}

export async function salvarClienteAction(_: Estado, form: FormData): Promise<Estado> {
  const a = await exigirDono();
  if (a.erro !== undefined) return { erro: a.erro };
  const id = String(form.get("id") ?? "");
  const d = ler(form);
  if (id) {
    if (id === a.op.empresaId && !d.setores.length) return { erro: "Escolha ao menos um setor." };
    const r = await atualizarCliente(id, d);
    if (!r.ok) return { erro: r.erro };
    revalidatePath("/admin", "layout");
    return { ok: "Cliente atualizado." };
  }
  const r = await criarCliente(d);
  if (!r.ok) return { erro: r.erro };
  revalidatePath("/admin/clientes");
  return { ok: "Cliente criado. Envie o link de acesso ao responsável.", linkAtivacao: r.linkAtivacao };
}

export async function situacaoClienteAction(_: Estado, form: FormData): Promise<Estado> {
  const a = await exigirDono();
  if (a.erro !== undefined) return { erro: a.erro };
  const id = String(form.get("id") ?? "");
  const ativa = form.get("ativa") === "true";
  if (id === a.op.empresaId) return { erro: "Você não pode suspender a sua própria empresa." };
  const r = await alterarSituacaoCliente(id, ativa);
  if (!r.ok) return { erro: r.erro };
  invalidarCatalogo();
  revalidatePath("/admin", "layout");
  return { ok: ativa ? "Acesso liberado." : "Acesso suspenso." };
}

export async function novoLinkClienteAction(_: Estado, form: FormData): Promise<Estado> {
  const a = await exigirDono();
  if (a.erro !== undefined) return { erro: a.erro };
  const r = await reenviarConvite(String(form.get("usuarioId") ?? ""));
  return r.ok ? { ok: "Novo link gerado.", linkAtivacao: r.data.linkAtivacao } : { erro: r.erro };
}
