import type { PapelUsuario, Usuario } from "./types";
import { setorDaRota } from "./setores";

// Quem acessa cada área do painel. Usado pela sidebar (esconde itens) e pelas páginas/ações (bloqueia).
// Na Fase A o banco repete estas regras nas policies de RLS — esta tabela não é a única barreira.
const TODOS: PapelUsuario[] = ["ADMIN", "GERENTE", "VENDEDOR", "CONFERENTE"];
const GESTAO: PapelUsuario[] = ["ADMIN", "GERENTE"];

export const ACESSO: [prefixo: string, papeis: PapelUsuario[]][] = [
  ["/admin/configuracoes", ["ADMIN"]],
  ["/admin/usuarios", ["ADMIN"]],
  ["/admin/relatorios", GESTAO],
  ["/admin/financeiro", GESTAO],
  ["/admin/convenios", GESTAO],
  ["/admin/festivais", GESTAO],
  ["/admin/agencias-parceiras", ["ADMIN"]],
  ["/admin/agencias", GESTAO],
  ["/admin/linhas", GESTAO],
  ["/admin/trechos", GESTAO],
  ["/admin/portos", GESTAO],
  ["/admin/embarcacoes", GESTAO],
  ["/admin/comodos", GESTAO],
  ["/admin/tripulantes", GESTAO],
  ["/admin/cancelamentos", ["ADMIN", "GERENTE", "VENDEDOR"]],
  ["/admin/caixa", ["ADMIN", "GERENTE", "VENDEDOR"]],
  ["/admin/vender", ["ADMIN", "GERENTE", "VENDEDOR"]],
  ["/admin/pedidos", ["ADMIN", "GERENTE", "VENDEDOR"]],
  ["/admin/embarque", ["ADMIN", "GERENTE", "CONFERENTE"]],
  ["/admin/encomendas", TODOS],
  ["/admin/viagens/extras", GESTAO],
  ["/admin/viagens", TODOS],
  ["/admin/mapa", TODOS],
  ["/admin", TODOS],
];

/** Quem está no painel: o papel dentro da empresa, os setores que ela contratou e se é o dono da plataforma */
export type Acesso = Pick<Usuario, "papel" | "setores" | "donoPlataforma">;

export function podeAcessar({ papel, setores, donoPlataforma }: Acesso, rota: string) {
  if (rota === "/admin/clientes" || rota.startsWith("/admin/clientes/")) return donoPlataforma;
  const setor = setorDaRota(rota);
  if (setor && !setores.includes(setor)) return false;
  const regra = ACESSO.find(([p]) => rota === p || rota.startsWith(p + "/"));
  return !regra || regra[1].includes(papel);
}
