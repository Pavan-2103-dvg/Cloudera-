with code_table_cessati as (
select "ATTIVITA AMMINISTRATIVE SINISTRI FERRARA	D182300190	Ufficio cessato nel 2015" as grnome
,'D182300190' as grpublicid
union all
select 'NON ASSICURATI ATTI ESECUTIVI	cc:12002	Ufficio cessato (retired)',
'cc:1200 '
union all
select 'PRONTO ASSISTANCE SERVIZI'
,'EXCOD_0001'
),
stg_no_cessati as (
select  a.*
from    ${db_staging}.av_st_unipolsai_essig_sinistri_stg_dati_uffici_liquidativi a
        left join
        code_table_cessati b
       -- on a.grnome = b.grnome
        on a.grpublicid = b.grpublicid
where b.grnome is null
),
stg_no_cessati_ranked as (
select  *
        , row_number () over (partition by grnome  order by grpublicid asc) as progressivo
from stg_no_cessati
)

insert overwrite table ${db_sinistri}.sinistri_attivita_gruppi
select *
from stg_no_cessati_ranked
where progressivo = 1
;