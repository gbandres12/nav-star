-- Separação entre clientes (empresas) da plataforma: A é a dona do site, B é um organizador de evento.
begin;
create extension if not exists pgtap;
select plan(27);

update public.empresas set site_publico = false;
insert into auth.users (id, email, aud, role) values
  ('d0000000-0000-0000-0000-00000000000a', 'iso_a@teste.com', 'authenticated', 'authenticated'),
  ('d0000000-0000-0000-0000-00000000000b', 'iso_b@teste.com', 'authenticated', 'authenticated'),
  ('d0000000-0000-0000-0000-00000000000c', 'iso_vend_b@teste.com', 'authenticated', 'authenticated');
insert into public.empresas (id, razao_social, nome_fantasia, cnpj, email, telefone, site_publico) values
  ('d1000000-0000-0000-0000-00000000000a', 'Iso A', 'Iso A', null, 'a@a.com', '1', true),
  ('d1000000-0000-0000-0000-00000000000b', 'Iso B', 'Iso B', null, 'b@b.com', '2', false);
insert into public.perfis (id, empresa_id, nome, papel, ativo) values
  ('d0000000-0000-0000-0000-00000000000a', 'd1000000-0000-0000-0000-00000000000a', 'Admin A', 'ADMIN', true),
  ('d0000000-0000-0000-0000-00000000000b', 'd1000000-0000-0000-0000-00000000000b', 'Admin B', 'ADMIN', true),
  ('d0000000-0000-0000-0000-00000000000c', 'd1000000-0000-0000-0000-00000000000b', 'Vend B', 'VENDEDOR', true);
insert into public.cidades (id, nome, uf, sigla, slug) values
  ('d2000000-0000-0000-0000-000000000001', 'Iso Origem', 'AM', 'IS1', 'iso-origem'),
  ('d2000000-0000-0000-0000-000000000002', 'Iso Destino', 'AM', 'IS2', 'iso-destino');
insert into public.portos (id, empresa_id, cidade_id, nome, taxa_embarque)
select ('d3000000-0000-0000-0000-0000000000' || e || n)::uuid, ('d1000000-0000-0000-0000-00000000000' || e)::uuid,
       ('d2000000-0000-0000-0000-00000000000' || n)::uuid, 'Porto ' || e || n, 5
from unnest(array['a','b']) e, unnest(array['1','2']) n;
insert into public.embarcacoes (id, empresa_id, nome, capacidade_passageiros, colunas_mapa)
select ('d4000000-0000-0000-0000-00000000000' || e)::uuid, ('d1000000-0000-0000-0000-00000000000' || e)::uuid, 'Lancha ' || e, 10, 4 from unnest(array['a','b']) e;
insert into public.assentos (embarcacao_id, codigo, fileira, coluna)
select ('d4000000-0000-0000-0000-00000000000' || e)::uuid, 'P' || n, 1, n from unnest(array['a','b']) e, generate_series(1, 4) n;
insert into public.linhas (id, empresa_id, nome, ativa)
select ('d5000000-0000-0000-0000-00000000000' || e)::uuid, ('d1000000-0000-0000-0000-00000000000' || e)::uuid, 'Linha ' || e, true from unnest(array['a','b']) e;
insert into public.paradas_linha (id, linha_id, porto_id, ordem, minutos_desde_origem)
select ('d6000000-0000-0000-0000-0000000000' || e || n)::uuid, ('d5000000-0000-0000-0000-00000000000' || e)::uuid,
       ('d3000000-0000-0000-0000-0000000000' || e || n)::uuid, n::int - 1, (n::int - 1) * 60
from unnest(array['a','b']) e, unnest(array['1','2']) n;
insert into public.tarifas_trecho (linha_id, origem_parada_id, destino_parada_id, valor)
select ('d5000000-0000-0000-0000-00000000000' || e)::uuid, ('d6000000-0000-0000-0000-0000000000' || e || '1')::uuid,
       ('d6000000-0000-0000-0000-0000000000' || e || '2')::uuid, 100 from unnest(array['a','b']) e;
insert into public.viagens (id, empresa_id, linha_id, embarcacao_id, partida, status, vendas_abertas)
select ('d7000000-0000-0000-0000-00000000000' || e)::uuid, ('d1000000-0000-0000-0000-00000000000' || e)::uuid,
       ('d5000000-0000-0000-0000-00000000000' || e)::uuid, ('d4000000-0000-0000-0000-00000000000' || e)::uuid,
       now() + interval '2 days', 'PROGRAMADA', true from unnest(array['a','b']) e;
-- B dá 20% para criança; A fica com o padrão de 50%
update public.descontos_tipo_passageiro set percentual = 20
where empresa_id = 'd1000000-0000-0000-0000-00000000000b' and tipo = 'CRIANCA';

create function pg_temp.pedido(viagem uuid, tipo text default 'INTEIRA') returns jsonb language sql as $$
  select jsonb_build_object('viagem_id', viagem, 'origem_ordem', 0, 'destino_ordem', 1, 'comprador_nome', 'Fulano',
    'comprador_telefone', '92999990000', 'metodo_pagamento', 'PIX',
    'passageiros', jsonb_build_array(jsonb_build_object('nome', 'Fulano', 'documento', '12345678900', 'tipo', tipo)));
$$;

-- Visitante do site: só a empresa A
set local role anon;
set local "request.jwt.claims" = '{"role": "anon"}';
select is((select count(*)::int from public.empresa_publica), 1, 'visitante vê uma empresa');
select is((select nome_fantasia from public.empresa_publica), 'Iso A', 'e é a do site');
select is((select count(*)::int from public.viagens where empresa_id = 'd1000000-0000-0000-0000-00000000000b'), 0, 'visitante não vê viagem de B');
select is((select count(*)::int from public.embarcacoes where nome = 'Lancha b'), 0, 'nem lancha de B');
select is((select count(*)::int from public.assentos where embarcacao_id = 'd4000000-0000-0000-0000-00000000000b'), 0, 'nem poltronas de B');
select is((select count(*)::int from public.tarifas_trecho where linha_id = 'd5000000-0000-0000-0000-00000000000b'), 0, 'nem preços de B');
select is((select count(*)::int from public.portos where nome like 'Porto b%'), 0, 'nem portos de B');
select is(jsonb_array_length(public.buscar_viagens('iso-origem', 'iso-destino', null)), 1, 'a busca do site só traz a viagem de A');
select is((select count(*)::int from public.calendario_viagens('iso-origem', 'iso-destino', (now() + interval '2 days')::date)), 1, 'o calendário também');
reset role;
select throws_ok($$select public.criar_pedido_site(pg_temp.pedido('d7000000-0000-0000-0000-00000000000b'))$$, 'P0001', 'Viagem não encontrada.', 'o site não vende viagem de B');
select lives_ok($$select public.criar_pedido_site(pg_temp.pedido('d7000000-0000-0000-0000-00000000000a'))$$, 'o site continua vendendo a de A');

-- Administrador de B
set local role authenticated;
set local "request.jwt.claims" = '{"sub": "d0000000-0000-0000-0000-00000000000b", "role": "authenticated"}';
select is((select count(*)::int from public.portos), 2, 'B só vê os próprios portos');
select is((select count(*)::int from public.descontos_tipo_passageiro where tipo = 'CRIANCA'), 1, 'B só vê os próprios descontos');
select is((select count(*)::int from public.pedidos), 0, 'B não vê pedidos de A');
with u as (update public.portos set taxa_embarque = 99 where nome = 'Porto a1' returning 1) select is((select count(*)::int from u), 0, 'B não altera porto de A');
select throws_ok($$select public.criar_pedido_balcao(pg_temp.pedido('d7000000-0000-0000-0000-00000000000a'))$$, 'P0001', 'Viagem informada não foi encontrada.', 'B não vende viagem de A');
select is((public.criar_pedido_balcao(pg_temp.pedido('d7000000-0000-0000-0000-00000000000b', 'CRIANCA'))->>'total')::numeric, 85::numeric, 'B vende a própria com o próprio desconto (100 - 20% + taxa 5)');
select throws_ok($$update public.empresas set setores = array['X']$$, '42501', null, 'B não muda os próprios setores');
select throws_ok($$insert into public.paradas_linha (linha_id, porto_id, ordem, minutos_desde_origem) values ('d5000000-0000-0000-0000-00000000000b', 'd3000000-0000-0000-0000-0000000000a1', 5, 500)$$, 'P0001', null, 'B não usa porto de A');
select lives_ok($$update public.empresas set nome_fantasia = 'Iso B2' where id = 'd1000000-0000-0000-0000-00000000000b'$$, 'B edita o próprio nome');

-- Vendedor de B tenta se promover
reset role; set local role authenticated;
set local "request.jwt.claims" = '{"sub": "d0000000-0000-0000-0000-00000000000c", "role": "authenticated"}';
select throws_ok($$update public.perfis set papel = 'ADMIN' where id = auth.uid()$$, '42501', null, 'vendedor não vira administrador');
select throws_ok($$update public.perfis set empresa_id = 'd1000000-0000-0000-0000-00000000000a' where id = auth.uid()$$, '42501', null, 'nem troca de empresa');
select throws_ok($$update public.perfis set dono_plataforma = true where id = auth.uid()$$, '42501', null, 'nem vira dono da plataforma');
select lives_ok($$update public.perfis set ultimo_acesso = now() where id = auth.uid()$$, 'mas o último acesso é gravado');

-- Suspensão
reset role;
update public.empresas set ativa = false where id = 'd1000000-0000-0000-0000-00000000000b';
set local role authenticated;
set local "request.jwt.claims" = '{"sub": "d0000000-0000-0000-0000-00000000000b", "role": "authenticated"}';
select is((select count(*)::int from public.pedidos), 0, 'suspenso não lê pedidos');
select is((select count(*)::int from public.viagens), 0, 'suspenso não lê viagens');
select throws_ok($$select public.criar_pedido_balcao(pg_temp.pedido('d7000000-0000-0000-0000-00000000000b'))$$, 'P0001', null, 'suspenso não vende');

select * from finish();
rollback;
