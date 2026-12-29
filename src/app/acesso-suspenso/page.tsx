import { ShieldAlert } from "lucide-react";
import { logoutAction } from "@/app/login/actions";

export const metadata = { title: "Acesso suspenso" };

export default function AcessoSuspenso() {
  return (
    <main className="grid min-h-screen place-items-center bg-slate-50 p-4">
      <div className="card max-w-md p-8 text-center">
        <ShieldAlert className="mx-auto text-amber-500" size={40} />
        <h1 className="mt-4 text-xl font-bold">Acesso suspenso</h1>
        <p className="mt-2 text-sm text-slate-600">Seu usuário ou a conta da sua empresa não está ativa. Fale com quem liberou o seu acesso.</p>
        <form action={logoutAction}><button className="btn-primary mt-6">Sair</button></form>
      </div>
    </main>
  );
}
