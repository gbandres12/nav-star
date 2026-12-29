"use client";

import { useActionState, useState } from "react";
import { Loader2 } from "lucide-react";
import type { Estado } from "@/lib/admin-actions";
import { novoLinkClienteAction, salvarClienteAction } from "@/lib/clientes-actions";
import { PACOTES, SETORES } from "@/lib/setores";
import { Campo, Mensagem } from "./action-form";
import { CopiarLink } from "./copiar-link";

export type ClienteEditavel = { id: string; nome: string; documento: string; email: string; telefone: string; setores: string[] };

function LinkAcesso({ state }: { state: Estado }) {
  if (!state?.linkAtivacao) return null;
  return (
    <div className="mt-4 rounded-xl border border-emerald-300 bg-emerald-50 p-4">
      <p className="mb-2 text-sm font-semibold text-emerald-800">Link para o responsável criar a senha</p>
      <CopiarLink link={state.linkAtivacao} />
    </div>
  );
}

export function ClienteForm({ c }: { c?: ClienteEditavel }) {
  const [state, action, pending] = useActionState(salvarClienteAction, undefined);
  // Campos controlados: em erro (e-mail repetido, por exemplo) nada do que foi digitado se perde
  const [v, setV] = useState({ nome: c?.nome ?? "", documento: c?.documento ?? "", responsavel: "", email: c?.email ?? "", telefone: c?.telefone ?? "" });
  const [setores, setSetores] = useState<string[]>(c?.setores ?? PACOTES[0].setores);
  const campo = (k: keyof typeof v) => ({ name: k, value: v[k], onChange: (e: { target: { value: string } }) => setV({ ...v, [k]: e.target.value }), className: "input" });
  const pacote = PACOTES.find((p) => p.setores.length === setores.length && p.setores.every((s) => setores.includes(s)))?.id;

  if (!c && state?.ok) return <div className="card p-5"><Mensagem state={state} /><LinkAcesso state={state} /></div>;
  return (
    <form action={action} className="space-y-6">
      {c && <input type="hidden" name="id" value={c.id} />}
      <div className="card grid gap-4 p-5 sm:grid-cols-2">
        <Campo label="Nome do cliente ou evento"><input {...campo("nome")} required minLength={3} /></Campo>
        <Campo label="CPF ou CNPJ (opcional)"><input {...campo("documento")} /></Campo>
        {!c && <Campo label="Responsável" dica="Será o administrador do painel deste cliente"><input {...campo("responsavel")} required minLength={3} /></Campo>}
        <Campo label={c ? "E-mail de contato" : "E-mail do responsável"} dica={c ? "Não muda o e-mail de login" : "Usado para entrar no sistema"}><input {...campo("email")} type="email" required /></Campo>
        <Campo label="WhatsApp"><input {...campo("telefone")} type="tel" /></Campo>
      </div>
      <fieldset className="card p-5">
        <legend className="sr-only">Setores</legend>
        <div className="mb-4 flex flex-wrap items-center gap-2">
          <h2 className="mr-auto font-bold">Setores liberados</h2>
          {PACOTES.map((p) => (
            <button key={p.id} type="button" aria-pressed={pacote === p.id} onClick={() => setSetores(p.setores)} className={pacote === p.id ? "btn-primary" : "btn-ghost"}>
              {p.nome}
            </button>
          ))}
        </div>
        <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-3">
          {SETORES.map((s) => (
            <label key={s.id} className="flex cursor-pointer gap-3 rounded-xl border border-slate-200 p-3 hover:border-rio-300">
              <input type="checkbox" name="setor" value={s.id} checked={setores.includes(s.id)} className="mt-0.5 h-4 w-4 accent-rio-700"
                onChange={(e) => setSetores(e.target.checked ? [...setores, s.id] : setores.filter((x) => x !== s.id))} />
              <span><span className="block text-sm font-semibold">{s.nome}</span><span className="block text-xs text-slate-500">{s.descricao}</span></span>
            </label>
          ))}
        </div>
      </fieldset>
      <div className="flex flex-wrap items-center gap-3">
        <button className="btn-primary" disabled={pending}>{pending && <Loader2 size={16} className="animate-spin" />}{c ? "Salvar" : "Criar cliente"}</button>
        <Mensagem state={state} />
      </div>
    </form>
  );
}

export function NovoLinkCliente({ usuarioId }: { usuarioId: string }) {
  const [state, action, pending] = useActionState(novoLinkClienteAction, undefined);
  return (
    <form action={action}>
      <input type="hidden" name="usuarioId" value={usuarioId} />
      <button className="btn-ghost" disabled={pending}>Gerar novo link de acesso</button>
      <Mensagem state={state} />
      <LinkAcesso state={state} />
    </form>
  );
}
