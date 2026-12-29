import Link from "next/link";
import { Plus } from "lucide-react";
import { Badge, PageHeader } from "@/components/ui";
import { clientes } from "@/lib/data/clientes";
import { garantirAcesso } from "@/lib/sessao";
import { SETORES } from "@/lib/setores";

export const metadata = { title: "Clientes" };

export default async function Clientes() {
  await garantirAcesso("/admin/clientes");
  const lista = await clientes();
  return (
    <>
      <PageHeader title="Clientes" subtitle="Quem usa o sistema e quais setores cada um tem liberados"
        actions={<Link href="/admin/clientes/novo" className="btn-primary"><Plus size={16} /> Novo cliente</Link>} />
      <ul className="card divide-y divide-slate-100">
        {lista.map((c) => (
          <li key={c.id}>
            <Link href={`/admin/clientes/${c.id}`} className="flex flex-wrap items-center gap-x-4 gap-y-1 p-5 hover:bg-slate-50">
              <span className="font-semibold">{c.nome}</span>
              <span className="text-sm text-slate-500">{c.administradores[0]?.nome ?? "Sem administrador"}</span>
              <span className="ml-auto text-sm text-slate-500">{c.setores.length === SETORES.length ? "Todos os setores" : `${c.setores.length} de ${SETORES.length} setores`}</span>
              <Badge status={c.ativa ? "ATIVA" : "INATIVA"} />
            </Link>
          </li>
        ))}
      </ul>
    </>
  );
}
