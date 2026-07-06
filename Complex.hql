with
-- la rete liquidativa va aggiornata alla situazione attuale
rete_liquidativa as (
    select
          des_l2 as livello2
        , uga_l2
        , des_l3 as livello3
        , uga_l3
        , des_l4 as livello4
        , uga_l4
        , des_l5 as livello5
        , uga_l5
        , des_l6 as livello6
        , uga_l6
        , des_l7 as livello7
        , uga_l7
        , cod_ispettorato
        , des_ispettorato
        , uga_concatenata
        , uga_staff
    from ${db_sinistri}.sinistri_rete_clg
    group by  des_l2
            , uga_l2
            , des_l3
            , uga_l3
            , des_l4
            , uga_l4
            , des_l5
            , uga_l5
            , des_l6
            , uga_l6
            , des_l7
            , uga_l7
            , cod_ispettorato
            , des_ispettorato
            , uga_concatenata
            , uga_staff

),

-- anche gli attributi delle unità liquidative vanno aggiornate
unita_liquidative as (
select
        ul.cod_ufficio_liquidativo,
        des_ufficio_liquidativo,
        flag_ul,
        cod_ispettorato
        --stg_dati_uffici_liquidativi-->us_sinistri_ho.gruppi_sinistri-->av_st_unipolsai_tempestivo_sinistri.gruppi_sinistri_av
    from ${db_staging}.av_st_unipolsai_essig_sinistri_stg_dati_uffici_liquidativi ul
    left join (
        select upper(cod_ufficio_liquidativo) as cod_ufficio_liquidativo ,
        max(cod_ispettorato) as cod_ispettorato
        from ${db_sinistri}.sinistri_rete_clg
        group by upper(cod_ufficio_liquidativo)) rete
    on upper(ul.cod_ufficio_liquidativo) = upper(rete.cod_ufficio_liquidativo)
)

-- stessa cosa per la rete commerciale
, rete_commerciale as (
    select
        id_agenzia_complessiva
        , id_agenzia_madre
        , provincia as provincia_agenzia
        , regione as regione_agenzia
        , des_canale as canale_agenzia
        , des_distretto as distretto_agenzia
        , des_area as area_agenzia
        , referente as rsca_agenzia
    from ${db_general}.rubrica_agenzie_complessiva
    group by id_agenzia_complessiva
           , id_agenzia_madre
           , provincia
           , regione
           , des_canale
           , des_distretto
           , des_area
           , referente
),
dati_agenzie_linear as (
select a.*
from    ${db_staging}.sys_unipolsai_codetable_staticload_stg_sinistri_agenzie_linear a
        left join ${db_general}.rubrica_agenzie_complessiva age_comp
        on a.id_agenzia_complessiva = age_comp.id_agenzia
where age_comp.id_agenzia is null
),
rete_commerciale_union as (
select
         id_agenzia_complessiva
        , id_agenzia_madre
       , provincia_agenzia
       , regione_agenzia
       , canale_agenzia
       , '' as distretto_agenzia
       , '' as area_agenzia
       , '' as rsca_agenzia
from    dati_agenzie_linear
union
select
        id_agenzia_complessiva
        , id_agenzia_madre
        , provincia_agenzia
        , regione_agenzia
        , canale_agenzia
        , distretto_agenzia
        , area_agenzia
        , rsca_agenzia
from    rete_commerciale
)
, max_db3_rispetto as
(
   select db3_max.id_sinistro
		, max(db3_max.data_aggiornamento_tabella) as data_aggiornamento_tabella
	 from ${db_sinistri}.sinistri_accesso_atti_attivita_documenti ad
     join ${db_sinistri}.sinistri_db3 db3_max
	   on db3_max.id_sinistro = ad.id_sinistro
	group by db3_max.id_sinistro
)
, max_db3_ies_rispetto as
(
select
    db3_max.id_sinistro
    , max(db3_max.data_aggiornamento_tabella) as data_aggiornamento_tabella
from ${db_sinistri}.sinistri_accesso_atti_attivita_documenti ad
join ${db_sinistri}.sinistri_db3_ies db3_max
  on db3_max.id_sinistro = ad.id_sinistro
group by db3_max.id_sinistro
)
, max_db3_union as
(
select id_sinistro, data_aggiornamento_tabella from max_db3_rispetto
union all
select id_sinistro, data_aggiornamento_tabella from max_db3_ies_rispetto
)
, max_db3_data as
(
select
    id_sinistro
    , max(data_aggiornamento_tabella) as data_aggiornamento_tabella
from max_db3_union
group by id_sinistro
)
insert overwrite table ${db_sinistri}.sinistri_accesso_atti_attivita_db3
select
    cast(current_date() as string) as data_creazione_tabella
	, max_data.id_sinistro
	, max_data.data_aggiornamento_tabella
	, db3.generazione
	, db3.tipologia_sinistro
	, db3.regione_accadimento
	, provreg.descr_provincia as provincia_accadimento
	, db3.cod_ispettorato
	, db3.des_ispettorato as des_ispettorato_db3
	, db3.cod_ufficio_liquidativo
	, db3.des_ufficio_liquidativo
	, db3.cod_age_compet_ult
	, db3.firma
	, db3.compagnia
	, db3.flag_no_card
	, rete_commerciale.id_agenzia_complessiva
    , rete_commerciale.id_agenzia_madre
    , nvl(rete_commerciale.provincia_agenzia, 'BO') as provincia_agenzia
    , rete_commerciale.regione_agenzia
    , rete_commerciale.canale_agenzia
    , rete_commerciale.distretto_agenzia
    , rete_commerciale.area_agenzia
    , rete_commerciale.rsca_agenzia
	, db3.liquidatore
    , coalesce(if(ul.flag_ul = 'S' and cast(db3.cod_ispettorato as string) = ul.cod_ispettorato,
        ul.des_ufficio_liquidativo, ''), '') as des_unita_liquidativa
    , if (rete_liquidativa.cod_ispettorato is not null, rete_liquidativa.livello2,code.des_l2) as livello2
    , if (rete_liquidativa.cod_ispettorato is not null, rete_liquidativa.livello3,code.des_l3) as livello3
    , if (rete_liquidativa.cod_ispettorato is not null, rete_liquidativa.livello4,code.des_l4) as livello4
    , if (rete_liquidativa.cod_ispettorato is not null, rete_liquidativa.livello5,code.des_l5) as livello5
    , if (rete_liquidativa.cod_ispettorato is not null, rete_liquidativa.livello6,code.des_l6) as livello6
    , if (rete_liquidativa.cod_ispettorato is not null, rete_liquidativa.livello7,code.des_l7) as livello7
	, if (rete_liquidativa.cod_ispettorato is not null, rete_liquidativa.des_ispettorato,code.des_ispettorato) as des_ispettorato
	, db3.profilo_sinistro
	, concat_ws('-',
          if (rete_liquidativa.cod_ispettorato is not null, rete_liquidativa.uga_concatenata, nvl(code.uga_concatenata,'' ))
        , if (rete_liquidativa.uga_staff is not null, rete_liquidativa.uga_staff, nvl(code.uga_staff,'' ))
      ) as uga_concatenata
    , db3.raggruppamento_ramo
from max_db3_data max_data
	inner join ${db_sinistri}.sinistri_db3 db3
	on max_data.id_sinistro = db3.id_sinistro
	and max_data.data_aggiornamento_tabella = db3.data_aggiornamento_tabella
left join ${db_staging}.av_st_unipolsai_essig_rubriche_stg_provreg_av provreg
    on trim(db3.provincia_accadimento) = trim(provreg.sigla_provincia)
left join rete_liquidativa
    on cast(db3.cod_ispettorato as string) = cast(rete_liquidativa.cod_ispettorato as string)
left join unita_liquidative ul
    on upper(trim(db3.cod_ufficio_liquidativo)) = upper(trim(ul.cod_ufficio_liquidativo))
left join ${db_sinistri}.sinistri_uffici_cessati code
    on db3.applicativo_gestionale_sinistro = code.applicativo_gestionale_sinistro
left join rete_commerciale_union rete_commerciale
    on cast(db3.cod_age_compet as string) = rete_commerciale.id_agenzia_complessiva
union
select
    cast(current_date() as string) as data_creazione_tabella
	, max_data.id_sinistro
	, max_data.data_aggiornamento_tabella
	, db3.generazione
	, null as tipologia_sinistro  -- il campo non è presente in
	, db3.regione_accadimento
	, provreg.descr_provincia as provincia_accadimento
	, db3.cod_ispettorato as cod_ispettorato
	, db3.des_ispettorato as des_ispettorato_db3
	, db3.cod_ufficio_liquidativo
	, null as des_ufficio_liquidativo
	, db3.cod_age_compet_ult
	, null as firma
	, db3.compagnia
	, db3.flag_no_card as flag_no_card
	, rete_commerciale.id_agenzia_complessiva
    , rete_commerciale.id_agenzia_madre
    , nvl(rete_commerciale.provincia_agenzia, 'BO') as provincia_agenzia
    , rete_commerciale.regione_agenzia
    , rete_commerciale.canale_agenzia
    , rete_commerciale.distretto_agenzia
    , rete_commerciale.area_agenzia
    , rete_commerciale.rsca_agenzia
	, db3.liquidatore
    , coalesce(if(ul.flag_ul = 'S' and cast(db3.cod_ispettorato as string) = ul.cod_ispettorato,
        ul.des_ufficio_liquidativo, ''), '') as des_unita_liquidativa
    , if (rete_liquidativa.cod_ispettorato is not null, rete_liquidativa.livello2,code.des_l2) as livello2
    , if (rete_liquidativa.cod_ispettorato is not null, rete_liquidativa.livello3,code.des_l3) as livello3
    , if (rete_liquidativa.cod_ispettorato is not null, rete_liquidativa.livello4,code.des_l4) as livello4
    , if (rete_liquidativa.cod_ispettorato is not null, rete_liquidativa.livello5,code.des_l5) as livello5
    , if (rete_liquidativa.cod_ispettorato is not null, rete_liquidativa.livello6,code.des_l6) as livello6
    , if (rete_liquidativa.cod_ispettorato is not null, rete_liquidativa.livello7,code.des_l7) as livello7
	, if (rete_liquidativa.cod_ispettorato is not null, rete_liquidativa.des_ispettorato,code.des_ispettorato) as des_ispettorato
	, null as profilo_sinistro
	, concat_ws('-',
          if (rete_liquidativa.cod_ispettorato is not null, rete_liquidativa.uga_concatenata, nvl(code.uga_concatenata,'' ))
        , if (rete_liquidativa.uga_staff is not null, rete_liquidativa.uga_staff, nvl(code.uga_staff,'' ))
      ) as uga_concatenata
    , db3.raggruppamento_ramo
from max_db3_data max_data
	inner join ${db_sinistri}.sinistri_db3_ies db3
	on max_data.id_sinistro = db3.id_sinistro
	and max_data.data_aggiornamento_tabella = db3.data_aggiornamento_tabella
left join ${db_staging}.av_st_unipolsai_essig_rubriche_stg_provreg_av provreg
    on trim(db3.provincia_accadimento) = trim(provreg.sigla_provincia)
left join rete_liquidativa
    on cast(db3.cod_ispettorato as string) = cast(rete_liquidativa.cod_ispettorato as string)
left join unita_liquidative ul
    on upper(trim(db3.cod_ufficio_liquidativo)) = upper(trim(ul.cod_ufficio_liquidativo))
left join ${db_sinistri}.sinistri_uffici_cessati code
    on db3.applicativo_gestionale_sinistro = code.applicativo_gestionale_sinistro
left join rete_commerciale_union rete_commerciale
    on cast(db3.cod_age_compet as string) = rete_commerciale.id_agenzia_complessiva
;