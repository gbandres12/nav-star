import { notFound } from "next/navigation";
import { ActionForm } from "@/components/admin/action-form";
import { ClienteForm, NovoLinkCliente } from "@/components/admin/cliente-form";
import { PageHeader } from "@/components/ui";
import { situacaoClienteAction } from "@/lib/clientes-actions";
import { cliente } from "@/lib/data/clientes";
import { dateTime } from "@/lib/format";
import { garantirAcesso } from "@/lib/sessao";

export const metadata = { title: "Cliente" };

export default async function ClienteDetalhe({ params }: PageProps<"/admin/clientes/[id]">) {
  const op = await garantirAcesso("/admin/clientes");
  const c = await cliente((await params).id);
  if (!c) notFound();
  return (
    <>
      <PageHeader title={c.nome} subtitle={c.ativa ? "Acesso liberado" : "Acesso suspenso"} />
      <ClienteForm c={{ id: c.id, nome: c.nome, documento: c.documento, email: c.email, telefone: c.telefone, setores: c.setores }} />
      <div className="card mt-6 p-5">
        <h2 className="mb-3 font-bold">Administradores</h2>
        <ul className="space-y-4">
          {c.administradores.map((a) => (
            <li key={a.id} className="space-y-2">
              <p className="text-sm"><strong>{a.nome}</strong> · {a.ultimoAcesso ? `último acesso ${dateTime(a.ultimoAcesso)}` : "ainda não entrou"}</p>
              {c.id !== op.empresaId && <NovoLinkCliente usuarioId={a.id} />}
            </li>
          ))}
        </ul>
      </div>
      {c.id !== op.empresaId && (
        <div className="card mt-6 p-5">
          <h2 className="font-bold">{c.ativa ? "Suspender acesso" : "Liberar acesso"}</h2>
          <p className="mt-1 text-sm text-slate-500">{c.ativa ? "Ninguém deste cliente consegue entrar ou vender. Os dados ficam guardados." : "O cliente volta a usar o sistema com os mesmos dados."}</p>
          <ActionForm action={situacaoClienteAction} submit={c.ativa ? "Suspender" : "Liberar"} confirmar={c.ativa ? `Suspender o acesso de ${c.nome}?` : undefined}>
            <input type="hidden" name="id" value={c.id} />
            <input type="hidden" name="ativa" value={String(!c.ativa)} />
          </ActionForm>
        </div>
      )}
    </>
  );
}
