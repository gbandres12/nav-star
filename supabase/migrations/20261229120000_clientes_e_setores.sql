-- Vários clientes (empresas) no mesmo banco: setores contratados, suspensão, painel do dono da plataforma e
-- fechamento do que ainda era compartilhado (portos, descontos, dados visíveis ao visitante do site).
-- Aplicar ANTES de publicar o código que depende dela.

-- ─── 1. Empresa: situação, setores e site ─────────────────────────────────────

alter table public.empresas
  add column ativa boolean not null default true,
  add column setores text[] not null default '{}',
  add column site_publico boolean not null default false;
alter table public.empresas alter column cnpj drop not null; -- organizador de evento pode não ter CNPJ

comment on column public.empresas.setores is 'Setores liberados no painel (ver src/lib/setores.ts)';
comment on column public.empresas.site_publico is 'A única empresa cujas viagens aparecem no site de vendas';

-- Quem já existe continua com tudo; o site segue sendo o da primeira empresa
update public.empresas set setores = array['VENDAS','EMBARQUE','VIAGENS','EMBARCACOES','ROTAS','RELATORIOS','FINANCEIRO',
  'EXTRAS','FESTIVAIS','CONVENIOS','AGENCIAS','ENCOMENDAS','TRIPULANTES'];
update public.empresas set site_publico = true
where id = (select id from public.empresas order by created_at, id limit 1);
create unique index empresas_um_site_publico on public.empresas (site_publico) where site_publico;

alter table public.perfis add column dono_plataforma boolean not null default false;
comment on column public.perfis.dono_plataforma is 'Pode criar e suspender clientes. Só o servidor altera.';

-- ─── 2. Permissões de coluna ──────────────────────────────────────────────────
-- Antes, qualquer usuário logado podia alterar papel e empresa_id do próprio perfil pela API.
revoke insert, update, delete, truncate on public.perfis from anon, authenticated;
grant update (ultimo_acesso) on public.perfis to authenticated;

-- O administrador do cliente edita os dados dele, mas não setores, situação nem site
revoke insert, update, delete, truncate on public.empresas from anon, authenticated;
grant update (
  razao_social, nome_fantasia, cnpj, inscricao_estadual, email, telefone, whatsapp, whatsapps, logo_url,
  minutos_reserva_site, tipo_servico, beneficios, multa_cancelamento_pct, horas_cancelamento_sem_multa,
  taxa_sistema_pct, pix_tipo, pix_chave, pix_nome, pix_cidade, horas_confirmacao_pix
) on public.empresas to authenticated;

-- ─── 3. Funções auxiliares ────────────────────────────────────────────────────
-- Empresa suspensa = sem empresa e sem papel: todas as policies e RPCs passam a recusar.

create or replace function private.empresa_atual()
returns uuid language sql stable security definer set search_path = '' as $$
  select p.empresa_id
  from public.perfis p
  join public.empresas e on e.id = p.empresa_id and e.ativa
  where p.id = (select auth.uid()) and p.ativo
  limit 1;
$$;

create or replace function private.papel_atual()
returns public.papel_usuario language sql stable security definer set search_path = '' as $$
  select p.papel
  from public.perfis p
  join public.empresas e on e.id = p.empresa_id and e.ativa
  where p.id = (select auth.uid()) and p.ativo
  limit 1;
$$;

create function private.empresa_do_site()
returns uuid language sql stable security definer set search_path = '' as $$
  select id from public.empresas where site_publico and ativa limit 1;
$$;
revoke all on function private.empresa_do_site() from public;
grant execute on function private.empresa_do_site() to anon, authenticated, service_role;

-- ─── 4. Portos por empresa ────────────────────────────────────────────────────

alter table public.portos add column empresa_id uuid references public.empresas(id) on delete cascade;
update public.portos set empresa_id = (select private.empresa_do_site());
alter table public.portos
  alter column empresa_id set not null,
  alter column empresa_id set default private.empresa_atual();
create index idx_portos_empresa_id on public.portos (empresa_id);

drop policy portos_select_anon on public.portos;
drop policy portos_select_authenticated on public.portos;
drop policy portos_insert_admin on public.portos;
drop policy portos_update_admin on public.portos;
drop policy portos_delete_admin on public.portos;
create policy portos_select_anon on public.portos for select to anon
  using (empresa_id = (select private.empresa_do_site()));
create policy portos_select_authenticated on public.portos for select to authenticated
  using (empresa_id = (select private.empresa_atual()));
create policy portos_insert_admin on public.portos for insert to authenticated
  with check (empresa_id = (select private.empresa_atual()) and (select private.tem_papel('ADMIN')));
create policy portos_update_admin on public.portos for update to authenticated
  using (empresa_id = (select private.empresa_atual()) and (select private.tem_papel('ADMIN')))
  with check (empresa_id = (select private.empresa_atual()) and (select private.tem_papel('ADMIN')));
create policy portos_delete_admin on public.portos for delete to authenticated
  using (empresa_id = (select private.empresa_atual()) and (select private.tem_papel('ADMIN')));

-- Cidades são uma lista comum: qualquer administrador acrescenta, ninguém altera ou apaga a que outro usa
drop policy cidades_update_admin on public.cidades;
drop policy cidades_delete_admin on public.cidades;

-- A linha não pode usar porto de outra empresa
create function private.validar_porto_da_parada()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if not exists (
    select 1 from public.linhas l join public.portos p on p.id = new.porto_id and p.empresa_id = l.empresa_id
    where l.id = new.linha_id
  ) then
    raise exception using errcode = 'P0001', message = 'O porto não pertence à empresa da linha.';
  end if;
  return new;
end;
$$;
revoke all on function private.validar_porto_da_parada() from public;
create trigger validar_porto_da_parada before insert or update of porto_id, linha_id on public.paradas_linha
  for each row execute function private.validar_porto_da_parada();

-- ─── 5. Descontos por empresa ─────────────────────────────────────────────────

alter table public.descontos_tipo_passageiro add column empresa_id uuid references public.empresas(id) on delete cascade;
update public.descontos_tipo_passageiro set empresa_id = (select private.empresa_do_site());
-- Num banco novo ainda não há empresa: as linhas padrão saem daqui e passam a nascer com cada empresa (item 6)
delete from public.descontos_tipo_passageiro where empresa_id is null;
alter table public.descontos_tipo_passageiro alter column empresa_id set not null;
alter table public.descontos_tipo_passageiro drop constraint descontos_tipo_passageiro_pkey;
alter table public.descontos_tipo_passageiro add primary key (empresa_id, tipo);

drop policy descontos_tipo_passageiro_select_anon on public.descontos_tipo_passageiro;
drop policy descontos_tipo_passageiro_select_authenticated on public.descontos_tipo_passageiro;
drop policy descontos_tipo_passageiro_update_admin on public.descontos_tipo_passageiro;
create policy descontos_tipo_passageiro_select_anon on public.descontos_tipo_passageiro for select to anon
  using (empresa_id = (select private.empresa_do_site()));
create policy descontos_tipo_passageiro_select_authenticated on public.descontos_tipo_passageiro for select to authenticated
  using (empresa_id = (select private.empresa_atual()));
create policy descontos_tipo_passageiro_update_admin on public.descontos_tipo_passageiro for update to authenticated
  using (empresa_id = (select private.empresa_atual()) and (select private.tem_papel('ADMIN')))
  with check (empresa_id = (select private.empresa_atual()) and (select private.tem_papel('ADMIN')));

alter table public.descontos_historico add column empresa_id uuid references public.empresas(id) on delete cascade;
update public.descontos_historico set empresa_id = (select private.empresa_do_site());
drop policy descontos_historico_select on public.descontos_historico;
create policy descontos_historico_select on public.descontos_historico for select to authenticated
  using (empresa_id = (select private.empresa_atual()) and (select private.tem_papel('ADMIN', 'GERENTE')));

create or replace function private.registrar_alteracao_desconto()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.percentual is distinct from old.percentual then
    insert into public.descontos_historico (empresa_id, tipo, percentual_anterior, percentual_novo, alterado_por)
    values (new.empresa_id, new.tipo, old.percentual, new.percentual, (select auth.uid()));
  end if;
  new.updated_at := now();
  return new;
end;
$$;

-- ─── 6. Toda empresa nasce com descontos e modelo de bilhete ──────────────────

create function private.preparar_empresa()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.descontos_tipo_passageiro (empresa_id, tipo, percentual, isento_taxa)
  select new.id, t, case when t = 'COLO' then 100 when t in ('CRIANCA', 'IDOSO', 'ESTUDANTE') then 50 when t = 'PCD' then 100 else 0 end,
         t = 'COLO'
  from unnest(enum_range(null::public.tipo_passageiro)) t
  on conflict do nothing;
  insert into public.configuracoes_bilhete (empresa_id, largura_mm, titulo, local_embarque)
  values (new.id, 80, 'CARTÃO DE EMBARQUE', 'A confirmar')
  on conflict do nothing;
  return new;
end;
$$;
revoke all on function private.preparar_empresa() from public;
create trigger preparar_empresa after insert on public.empresas
  for each row execute function private.preparar_empresa();

-- ─── 7. O visitante do site só enxerga a empresa do site ──────────────────────
-- Paradas, tarifas, horários, fotos e viagens de festival herdam o filtro de linhas e festivais.

drop policy empresas_select_anon on public.empresas;
create policy empresas_select_anon on public.empresas for select to anon using (id = (select private.empresa_do_site()));
drop policy linhas_select_anon on public.linhas;
create policy linhas_select_anon on public.linhas for select to anon
  using (ativa and empresa_id = (select private.empresa_do_site()));
drop policy viagens_select_anon on public.viagens;
create policy viagens_select_anon on public.viagens for select to anon
  using (status <> 'CANCELADA' and empresa_id = (select private.empresa_do_site()));
drop policy embarcacoes_select_anon on public.embarcacoes;
create policy embarcacoes_select_anon on public.embarcacoes for select to anon
  using (empresa_id = (select private.empresa_do_site()));
drop policy assentos_select_anon on public.assentos;
create policy assentos_select_anon on public.assentos for select to anon
  using (exists (select 1 from public.embarcacoes e where e.id = embarcacao_id));
drop policy fest_anon on public.festivais;
create policy fest_anon on public.festivais for select to anon
  using (publicado and fim >= current_date and empresa_id = (select private.empresa_do_site()));
drop policy taxas_trecho_select on public.taxas_embarque_trecho;
create policy taxas_trecho_select_anon on public.taxas_embarque_trecho for select to anon
  using (empresa_id = (select private.empresa_do_site()));
create policy taxas_trecho_select_authenticated on public.taxas_embarque_trecho for select to authenticated
  using (empresa_id = (select private.empresa_atual()));
-- Tabela sem empresa e sem uso: fecha até ter dono
drop policy clientes_select_authenticated on public.clientes;

-- ─── 8. Funções de venda e busca ──────────────────────────────────────────────
-- Trocas pontuais sobre a definição atual (as funções têm centenas de linhas). Se algum trecho não for achado
-- exatamente uma vez, a migração inteira é desfeita.

do $migra$
declare
  t record;
  v_def text;
begin
  for t in select * from (values
    ('private.criar_pedido', 'where tipo = v_p_tipo;', 'where tipo = v_p_tipo and empresa_id = v_viagem.empresa_id;'),
    ('private.criar_pedido', 'if not v_viagem.vendas_abertas then',
     $x$if p_canal = 'SITE' and v_viagem.empresa_id is distinct from private.empresa_do_site() then
    raise exception using errcode = 'P0001', message = 'Viagem não encontrada.';
  end if;

  if not v_viagem.vendas_abertas then$x$),
    ('private.ajustar_pedido_balcao', 'where d.tipo = pas.tipo)', 'where d.tipo = pas.tipo and d.empresa_id = pas.empresa_id)'),
    ('private.preco_tabela', 'where d.tipo = p_tipo;',
     'where d.tipo = p_tipo and d.empresa_id = (select v.empresa_id from public.viagens v where v.id = p_viagem_id);'),
    ('private.preco_tabela_convenio', 'where d.tipo = p_tipo;', 'where d.tipo = p_tipo and d.empresa_id = v_viagem.empresa_id;'),
    ('private.taxa_embarque_agencia', 'where d.tipo = p_tipo;',
     'where d.tipo = p_tipo and d.empresa_id = (select v.empresa_id from public.viagens v where v.id = p_viagem_id);'),
    ('public.criar_pedido_balcao', 'from public.viagens v where v.id = v_viagem_id;',
     'from public.viagens v where v.id = v_viagem_id and v.empresa_id = v_empresa_id;'),
    ('public.buscar_viagens', 'where v.vendas_abertas = true',
     'where v.empresa_id = coalesce((select private.empresa_atual()), (select private.empresa_do_site()))
      and v.vendas_abertas = true'),
    ('public.calendario_viagens', 'where v.vendas_abertas = true',
     'where v.empresa_id = coalesce((select private.empresa_atual()), (select private.empresa_do_site()))
      and v.vendas_abertas = true')
  ) as x(funcao, de, para)
  loop
    select pg_get_functiondef(t.funcao::regproc) into v_def;
    if (length(v_def) - length(replace(v_def, t.de, ''))) / length(t.de) <> 1 then
      raise exception 'Trecho não encontrado uma única vez em %: %', t.funcao, t.de;
    end if;
    execute replace(v_def, t.de, t.para);
  end loop;
end;
$migra$;
