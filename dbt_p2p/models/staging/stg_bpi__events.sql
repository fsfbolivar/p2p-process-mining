with src as (
    select * from {{ source('bpi', 'bpi2019') }}
),

catalog as (
    select * from {{ ref('activity_catalog') }}
),

renamed as (
    select
        case_concept_name                          as case_id,
        case_Purchasing_Document                   as po_number,
        case_Item                                  as po_item,
        concept_name                               as activity,
        time_timestamp                             as event_ts_utc,
        time_timestamp at time zone 'Europe/Amsterdam' as event_ts_local_raw,
        nullif(nullif("User", 'NONE'), '')         as user_id,
        "Cumulative_net_worth_(EUR)"               as cumulative_net_worth_eur,
        case_Vendor                                as vendor_id,
        case_Name                                  as vendor_name,
        case_Company                               as company_code,
        case_Document_Type                         as document_type,
        case_Item_Type                             as item_type,
        case_Item_Category                         as item_category,
        case_Spend_area_text                       as spend_area,
        case_Sub_spend_area_text                   as sub_spend_area,
        case_Spend_classification_text             as spend_classification,
        case_Source                                as source_system,
        case_Purch_Doc_Category_name               as purch_doc_category,
        "case_GR-Based_Inv_Verif"                  as is_gr_based_iv,
        case_Goods_Receipt                         as requires_goods_receipt
    from src
),

-- Decisión 1: se excluyen casos completos, no eventos sueltos
out_of_window_cases as (
    select distinct case_id
    from renamed
    where event_ts_utc <  timestamptz '2017-01-01 00:00:00+00'
       or event_ts_utc >= timestamptz '2019-01-19 00:00:00+00'
)

select
    row_number() over (
        order by r.case_id, r.event_ts_utc, c.activity_rank, r.activity
    )                                                   as event_id,
    r.*,
    -- Decisión 2: los eventos que solo tienen fecha van al inicio del día local
    case when c.is_date_only
         then cast(date_trunc('day', r.event_ts_local_raw) as timestamp)
         else r.event_ts_local_raw
    end                                                 as event_ts,
    c.event_code,
    c.erp_table,
    c.stage,
    c.activity_rank,
    c.is_date_only,
    c.is_rework,
    -- Decisión 4: clasificación de usuarios
    case when r.user_id ilike 'batch%' then 'batch'
         when r.user_id is null        then 'not_recorded'
         else 'human'
    end                                                 as user_type
from renamed r
left join catalog c using (activity)
where r.case_id not in (select case_id from out_of_window_cases)
