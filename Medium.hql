with ultima_foto as (
    select
        massimo, minimo
    from ${db_sinistri}.sinistri_attivita_mensile_date
),
 ultima_foto_settimanale as (
    select
        massimo as massimo_settimanale
    from ${db_sinistri}.sinistri_attivita_settimanale_date
)
, calendario_fine_mese as (
    select
        `date`
        , month
        , year
        , massimo_settimanale
        , if (rank () over (order by `date` desc)=1,massimo_settimanale, cast(`date` as string)) as massimo_mensile_settimanale
    from ${db_general}.calendar
    cross join ultima_foto_settimanale
    -- rolling 13 mesi fino al mese successivo
    where calendar.`date` between (select minimo from ultima_foto limit 1) and add_months((select to_date(trunc(massimo,'MM')) from ultima_foto limit 1), 1)                        --
    and calendar.is_last_day_of_month = 'S'
),
raggruppamento_base as (
    select calendar.`date` as data_riferimento
        , att.max_data_edizione as max_data_edizione
        , att.compagnia as codice_compagnia
        , att.cod_grp_assegnata_attivita as codice_grp_assegnata_attivita
        , att.tipo_attivita
        , att.stato_attivita
        , att.cod_activity_pattern
        , if(cast(substr(data_creazione,6,2) as int) = calendar.month
            and cast(substr(data_creazione,1,4) as int) = calendar.year
            and data_creazione <= calendar.massimo_mensile_settimanale
            , 'S', 'N') as flag_creata_nel_mese
        , if(cast(substr(data_chiusura_attivita,6,2) as int) = calendar.month
                    and cast(substr(data_chiusura_attivita,1,4) as int) = calendar.year
                    and data_chiusura_attivita <= calendar.massimo_mensile_settimanale
                    , 'S', 'N') as flag_chiusa_nel_mese
        , case
            when coalesce(data_chiusura_attivita, calendar.massimo_mensile_settimanale) > data_target_attivita then 'S'
            else     'N'
          end as flag_scaduta
        , if(data_target_attivita is null , 'N', 'S') as flag_con_termine
        , case
            when coalesce(data_chiusura_attivita, calendar.massimo_mensile_settimanale) > data_target_attivita then
                    case

                        when coalesce(data_chiusura_attivita, calendar.massimo_mensile_settimanale) <= date_add(data_target_attivita,5) then 'Scaduta tra 0 e 5 giorni'
                        when coalesce(data_chiusura_attivita, calendar.massimo_mensile_settimanale) <= date_add(data_target_attivita,10) then 'Scaduta tra 6 e 10 giorni'
                        when coalesce(data_chiusura_attivita, calendar.massimo_mensile_settimanale) <= date_add(data_target_attivita,15) then 'Scaduta tra 11 e 15 giorni'
                        when coalesce(data_chiusura_attivita, calendar.massimo_mensile_settimanale) <= date_add(data_target_attivita,20) then 'Scaduta tra 16 e 20 giorni'
                        when coalesce(data_chiusura_attivita, calendar.massimo_mensile_settimanale) <= date_add(data_target_attivita,60) then 'Scaduta tra 21 giorni e 2 mesi'
                        else 'Scaduta da oltre 2 mesi'
                    end
            when data_target_attivita is null then 'Senza termine'
            else 'Non scaduta'
          end as descrizione_scaduta
        ----
        , if(data_escalatio_attivita = '1900-01-01' or data_escalatio_attivita is null, 'N', 'S') as flag_scalata
        , if(att.data_chiusura_attivita > calendar.massimo_mensile_settimanale  or att.data_chiusura_attivita > calendar.massimo_mensile_settimanale   or att.data_chiusura_attivita is null, 'S', 'N') as flag_aperta
        , att.cod_matricola_assegnata_attivita
        , att.cod_clg_assegnato_attivita
        , att.des_gruppo_assegnato_attivita
        , att.cod_grp_assegnata_attivita
        , cod_ispettorato
        , cod_age_compet
        , sum(if(att.data_creazione <= calendar.massimo_mensile_settimanale, num_attivita, 0)) as totale
    from calendario_fine_mese calendar
    join ${db_sinistri}.sinistri_attivita_mensile_view att
        on 1=1
    group by 1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20
    having sum(if(att.data_creazione <= calendar.massimo_mensile_settimanale, num_attivita, 0)) > 0
),
rete_liquidativa as (
    select
        des_l2 as livello2,
        uga_l2,
        des_l3 as livello3,
        uga_l3,
        des_l4 as livello4,
        uga_l4,
        des_l5 as livello5,
        uga_l5,
        des_l6 as livello6,
        uga_l6,
        des_l7 as livello7,
        uga_l7,
        cod_ispettorato,
        des_ispettorato,
        uga_staff,
        uga_concatenata
    from ${db_sinistri}.sinistri_rete_clg
    group by 1 ,2 ,3 ,4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16
)
, rete_commerciale as (
    select
        id_agenzia
        , id_agenzia_complessiva
        , id_agenzia_madre
        , provincia as provincia_agenzia
        , regione as regione_agenzia
        , des_canale as canale_agenzia
        , des_distretto as distretto_agenzia
        , des_area as area_agenzia
        , referente as rsca_agenzia
    from ${db_general}.rubrica_agenzie_complessiva
    group by 1, 2, 3, 4, 5, 6, 7, 8, 9
)
insert overwrite table ${db_sinistri}.sinistri_attivita_mensile
select
    att.*
    , if(com.compagnia is null, 'Unipol', trim(com.compagnia)) as descrizione_compagnia
    , claim.subject as subject
    , claim.desc_claimstage_ext as desc_claimstage_ext
    , regexp_replace(coalesce(tipo.tipologia_activity, 'ALTRO'), '_', ' ') as tipologia_activity
    , livello2
    , livello3
    , livello4
    , livello5
    , livello6
    , livello7
    , des_ispettorato
from raggruppamento_base att
left join ${db_sinistri}.sinistri_attivita_typelist_attivita_sinistri claim
    on substring(att.cod_activity_pattern,1,50) = claim.cod_activity_pattern
left join ${db_staging}.av_st_unipolsai_tempestivo_sinistri_stg_sinistri_attivita_tipologia_av tipo
    on att.cod_activity_pattern = tipo.activity_cod
left join ${db_staging}.sys_unipolsai_codetable_staticload_stg_sinistri_compagnia com
    on att.codice_compagnia = com.cod_compagnia_sinistro
left join rete_liquidativa rl
     on cast(att.cod_ispettorato as string)  = rl.cod_ispettorato
left join rete_commerciale
    on cast(att.cod_age_compet as string) = rete_commerciale.id_agenzia
