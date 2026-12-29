import { ClienteForm } from "@/components/admin/cliente-form";
import { PageHeader } from "@/components/ui";
import { garantirAcesso } from "@/lib/sessao";

export const metadata = { title: "Novo cliente" };

export default async function NovoCliente() {
  await garantirAcesso("/admin/clientes");
  return (
    <>
      <PageHeader title="Novo cliente" subtitle="Cria a conta, libera os setores e gera o link de acesso do responsável" />
      <ClienteForm />
    </>
  );
}
