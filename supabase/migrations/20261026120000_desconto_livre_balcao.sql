-- Desconto livre e ajuste da taxa de embarque na emissão do balcão. Re-executável.
-- payload.desconto_livre = { tipo: 'PERCENTUAL' | 'VALOR', valor }: abate das passagens (não da taxa), rateado
--   proporcionalmente ao valor de cada passagem; o total abatido fica em pedidos.desconto.
-- payload.taxa_embarque = { cobrar: boolean, valor }: substitui a taxa do porto de embarque só nesta venda.
--   Criança de colo e tipos isentos continuam sem taxa.

create or replace function private.ajustar_pedido_balcao(p_pedido_id uuid, payload jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_desc jsonb := payload->'desconto_livre';
  v_taxa jsonb := payload->'taxa_embarque';
  v_tipo text;
  v_valor numeric;
  v_taxa_unit numeric(10,2);
  v_subtotal numeric(10,2);
  v_desconto numeric(10,2) := 0;
  v_resto numeric(10,2);
  v_ultima uuid;
  v_comissao_pct numeric(5,2);
  r record;
begin
  if v_taxa is not null and jsonb_typeof(v_taxa) = 'object' then
    if coalesce((v_taxa->>'cobrar')::boolean, true) then
      v_taxa_unit := round(coalesce(nullif(v_taxa->>'valor', '')::numeric, 0), 2);
      if v_taxa_unit < 0 then
        raise exception using errcode = 'P0001', message = 'Taxa de embarque inválida.';
      end if;
    else
      v_taxa_unit := 0;
    end if;
    update public.passagens pas
    set taxa_embarque = case
          when pas.tipo = 'COLO' or coalesce((select d.isento_taxa from public.descontos_tipo_passageiro d where d.tipo = pas.tipo), false) then 0
          else v_taxa_unit
        end,
        updated_at = now()
    where pas.pedido_id = p_pedido_id;
  end if;

  select coalesce(sum(valor), 0) into v_subtotal from public.passagens where pedido_id = p_pedido_id;

  if v_desc is not null and jsonb_typeof(v_desc) = 'object' then
    v_tipo := upper(coalesce(v_desc->>'tipo', 'VALOR'));
    v_valor := coalesce(nullif(v_desc->>'valor', '')::numeric, 0);
    if v_valor < 0 or (v_tipo = 'PERCENTUAL' and v_valor > 100) then
      raise exception using errcode = 'P0001', message = 'Desconto inválido.';
    end if;
    v_desconto := least(v_subtotal, round(case when v_tipo = 'PERCENTUAL' then v_subtotal * v_valor / 100 else v_valor end, 2));
  end if;

  if v_desconto > 0 then
    -- Rateio proporcional; a última passagem absorve o arredondamento
    v_resto := v_desconto;
    for r in select id, valor from public.passagens where pedido_id = p_pedido_id and valor > 0 order by valor, id loop
      v_ultima := r.id;
    end loop;
    for r in select id, valor from public.passagens where pedido_id = p_pedido_id and valor > 0 and id <> v_ultima loop
      update public.passagens set valor = valor - round(r.valor * v_desconto / v_subtotal, 2), updated_at = now() where id = r.id;
      v_resto := v_resto - round(r.valor * v_desconto / v_subtotal, 2);
    end loop;
    update public.passagens set valor = greatest(valor - v_resto, 0), updated_at = now() where id = v_ultima;
  end if;

  if v_desconto > 0 or v_taxa is not null then
    select a.comissao_percentual into v_comissao_pct
    from public.pedidos p join public.agencias a on a.id = p.agencia_id where p.id = p_pedido_id;
    update public.pedidos p
    set subtotal = s.sub, taxas = s.tx, desconto = v_desconto, total = s.sub + s.tx,
        comissao_agencia = round(s.sub * coalesce(v_comissao_pct, 0) / 100, 2), updated_at = now()
    from (select coalesce(sum(valor), 0) sub, coalesce(sum(taxa_embarque), 0) tx from public.passagens where pedido_id = p_pedido_id) s
    where p.id = p_pedido_id;
    update public.pagamentos pg set valor = p.total, updated_at = now()
    from public.pedidos p where p.id = p_pedido_id and pg.pedido_id = p.id;
  end if;
end;
$$;

revoke execute on function private.ajustar_pedido_balcao(uuid, jsonb) from public, anon, authenticated;

create or replace function public.criar_pedido_balcao(payload jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_vendedor_id uuid;
  v_agencia_id uuid;
  v_empresa_id uuid;
  v_ativo boolean;
  v_canal public.canal_venda;
  v_viagem_id uuid;
  v_linha_id uuid;
  v_metodo text;
  v_caixa uuid;
  v_res jsonb;
  v_payload jsonb := payload;
begin
  if not (select private.tem_papel('VENDEDOR'::public.papel_usuario, 'GERENTE'::public.papel_usuario, 'ADMIN'::public.papel_usuario)) then
    raise exception using errcode = 'P0001', message = 'Acesso não autorizado para criação de pedido no balcão.';
  end if;

  v_vendedor_id := (select auth.uid());
  select p.agencia_id, p.empresa_id, p.ativo
  into v_agencia_id, v_empresa_id, v_ativo
  from public.perfis p
  where p.id = v_vendedor_id;

  if not found or not coalesce(v_ativo, false) then
    raise exception using errcode = 'P0001', message = 'Perfil do operador não encontrado ou inativo.';
  end if;

  if v_agencia_id is not null then
    v_canal := 'AGENCIA'::public.canal_venda;
  else
    v_canal := 'BALCAO'::public.canal_venda;
  end if;

  v_viagem_id := coalesce(nullif(payload->>'viagem_id', '')::uuid, nullif(payload->>'viagemId', '')::uuid);
  if v_viagem_id is null then
    raise exception using errcode = 'P0001', message = 'Viagem não informada no pedido.';
  end if;

  select v.linha_id into v_linha_id from public.viagens v where v.id = v_viagem_id;
  if not found then
    raise exception using errcode = 'P0001', message = 'Viagem informada não foi encontrada.';
  end if;

  if exists (select 1 from public.perfis_linhas pl where pl.perfil_id = v_vendedor_id) then
    if not exists (select 1 from public.perfis_linhas pl where pl.perfil_id = v_vendedor_id and pl.linha_id = v_linha_id) then
      raise exception using errcode = 'P0001', message = 'Vendedor não possui permissão para emitir passagens nesta linha.';
    end if;
  end if;

  -- Desconto livre e ajuste de taxa: só no balcão da empresa, não no portal das agências
  if v_agencia_id is not null and (payload ? 'desconto_livre' or payload ? 'taxa_embarque') then
    raise exception using errcode = 'P0001', message = 'Desconto livre e ajuste de taxa não estão disponíveis para agências.';
  end if;

  -- Telefone do comprador é opcional no balcão
  if length(trim(coalesce(payload->'comprador'->>'telefone', payload->>'comprador_telefone', payload->>'compradorTelefone', ''))) < 5 then
    v_payload := ((payload #- '{comprador,telefone}') - 'compradorTelefone') || jsonb_build_object('comprador_telefone', 'Não informado');
  end if;

  -- Caixa do operador
  v_metodo := upper(trim(coalesce(payload->>'metodo', payload->>'metodo_pagamento', 'PIX')));
  select c.id into v_caixa from public.caixa_sessoes c where c.usuario_id = v_vendedor_id and c.fechado_em is null;
  if v_metodo = 'DINHEIRO' and v_caixa is null then
    raise exception using errcode = 'P0001', message = 'Abra o seu caixa antes de vender em dinheiro.';
  end if;

  v_res := private.criar_pedido(v_payload, v_canal, v_vendedor_id, v_agencia_id, true);
  perform private.ajustar_pedido_balcao((v_res->>'id')::uuid, payload);
  select jsonb_set(v_res, '{total}', to_jsonb(p.total)) into v_res from public.pedidos p where p.id = (v_res->>'id')::uuid;

  if v_caixa is not null then
    update public.pagamentos set caixa_id = v_caixa where pedido_id = (v_res->>'id')::uuid;
  end if;

  return v_res;
end;
$function$;

revoke execute on function public.criar_pedido_balcao(jsonb) from public, anon;
grant execute on function public.criar_pedido_balcao(jsonb) to authenticated, service_role;
