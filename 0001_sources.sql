insert into public.data_sources(name,authority,official_url,description) values
('Election Commission of India','ECI','https://www.eci.gov.in/','Official national election information and results; import only datasets explicitly published for reuse.'),
('Chief Electoral Officer, Madhya Pradesh','CEO Madhya Pradesh','https://ceoelection.mp.gov.in/','State election administration, electoral rolls and constituency information; use aggregate data only.'),
('Madhya Pradesh State Election Commission','MP State Election Commission','https://mplocalelection.mp.gov.in/','Local body election information and results; verify current official portal and dataset terms before ingestion.')
on conflict do nothing;
insert into public.geo_nodes(level,code,name_en,name_hi,source_name,source_url,source_record_id)
select 'state','MP','Madhya Pradesh','मध्य प्रदेश','Official state master','https://mp.gov.in/','IN-MP'
where not exists(select 1 from public.geo_nodes where level='state' and code='MP');
