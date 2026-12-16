-- ============================================================
-- Motorcycle makes and models for listings (app + website).
--
-- Run once in the Supabase SQL editor, BEFORE releasing an app or
-- website version that writes listings.brand / listings.model.
-- Safe to run again: it only adds what is missing.
--
-- Admins can add makes and models later in the table editor; apps
-- read the catalog at runtime, so no app update is needed for that.
-- ============================================================

create table if not exists moto_brands (
  id text primary key,                      -- slug, e.g. 'harley-davidson'
  name text not null unique,                -- shown and stored in listings.brand
  popular boolean not null default false,   -- listed first in pickers
  sort int not null default 100
);

create table if not exists moto_models (
  id bigint generated always as identity primary key,
  brand text not null references moto_brands(id) on delete cascade,
  name text not null,                       -- stored in listings.model
  unique (brand, name)
);
create index if not exists moto_models_brand_idx on moto_models (brand);

alter table moto_brands enable row level security;
alter table moto_models enable row level security;

drop policy if exists moto_brands_read on moto_brands;
create policy moto_brands_read on moto_brands for select using (true);
drop policy if exists moto_brands_admin on moto_brands;
create policy moto_brands_admin on moto_brands for all using (public.is_admin()) with check (public.is_admin());

drop policy if exists moto_models_read on moto_models;
create policy moto_models_read on moto_models for select using (true);
drop policy if exists moto_models_admin on moto_models;
create policy moto_models_admin on moto_models for all using (public.is_admin()) with check (public.is_admin());

grant select on moto_brands, moto_models to anon, authenticated;

-- Listings keep the free-text title (older app versions still use it);
-- brand/model hold the picked values. Text, not a foreign key, so
-- "Other" with a typed name still works.
alter table listings add column if not exists brand text;
alter table listings add column if not exists model text;
alter table listings drop constraint if exists listings_brand_model_chk;
alter table listings add constraint listings_brand_model_chk
  check (char_length(coalesce(brand, '')) <= 40 and char_length(coalesce(model, '')) <= 60);
create index if not exists listings_brand_idx on listings (brand) where not blocked;

-- ---------- makes ----------
insert into moto_brands (id, name, popular, sort) values
  ('honda', 'Honda', true, 1),
  ('yamaha', 'Yamaha', true, 2),
  ('suzuki', 'Suzuki', true, 3),
  ('kawasaki', 'Kawasaki', true, 4),
  ('bmw', 'BMW', true, 5),
  ('ktm', 'KTM', true, 6),
  ('ducati', 'Ducati', true, 7),
  ('harley-davidson', 'Harley-Davidson', true, 8),
  ('bajaj', 'Bajaj', true, 9),
  ('lifan', 'Lifan', true, 10),
  ('kayo', 'Kayo', true, 11),
  ('cfmoto', 'CFMOTO', true, 12),
  ('yadea', 'Yadea', true, 13),
  ('niu', 'NIU', true, 14),
  ('racer', 'Racer', true, 15),
  ('triumph', 'Triumph', false, 100),
  ('aprilia', 'Aprilia', false, 100),
  ('vespa', 'Vespa', false, 100),
  ('piaggio', 'Piaggio', false, 100),
  ('benelli', 'Benelli', false, 100),
  ('tvs', 'TVS', false, 100),
  ('hero', 'Hero', false, 100),
  ('royal-enfield', 'Royal Enfield', false, 100),
  ('husqvarna', 'Husqvarna', false, 100),
  ('gasgas', 'GasGas', false, 100),
  ('beta', 'Beta', false, 100),
  ('sherco', 'Sherco', false, 100),
  ('loncin', 'Loncin', false, 100),
  ('zongshen', 'Zongshen', false, 100),
  ('haojue', 'Haojue', false, 100),
  ('voge', 'Voge', false, 100),
  ('qj-motor', 'QJ Motor', false, 100),
  ('zontes', 'Zontes', false, 100),
  ('kove', 'Kove', false, 100),
  ('keeway', 'Keeway', false, 100),
  ('motoland', 'Motoland', false, 100),
  ('stels', 'Stels', false, 100),
  ('sym', 'SYM', false, 100),
  ('kymco', 'Kymco', false, 100),
  ('peugeot', 'Peugeot', false, 100),
  ('hyosung', 'Hyosung', false, 100),
  ('daelim', 'Daelim', false, 100),
  ('super-soco', 'Super Soco', false, 100),
  ('segway', 'Segway', false, 100),
  ('sur-ron', 'Sur-Ron', false, 100),
  ('talaria', 'Talaria', false, 100),
  ('indian', 'Indian', false, 100),
  ('moto-guzzi', 'Moto Guzzi', false, 100),
  ('mv-agusta', 'MV Agusta', false, 100),
  ('can-am', 'Can-Am', false, 100),
  ('ural', 'Ural', false, 100),
  ('dnepr', 'Dnepr', false, 100),
  ('izh', 'IZH', false, 100),
  ('minsk', 'Minsk', false, 100),
  ('jawa', 'Jawa', false, 100),
  ('voskhod', 'Voskhod', false, 100)
on conflict (id) do nothing;

-- ---------- models ----------
insert into moto_models (brand, name)
select v.brand, unnest(v.models)
from (values
  ('honda', array['CB125F','CB125R','CB150R','CB190R','CB300R','CB500F','CB500X','CB650R','CB1000R','CBR125R','CBR150R','CBR250RR','CBR500R','CBR600RR','CBR650R','CBR1000RR Fireblade','CRF150L','CRF250L','CRF300L','CRF450R','Africa Twin','NC750X','NX500','Transalp','Hornet 750','Rebel 500','Rebel 1100','Shadow 750','Gold Wing','VFR800','X-ADV','Forza 125','Forza 350','PCX 125','PCX 160','SH125i','SH150i','ADV 160','Dio','Lead 125','Vision 110','Super Cub','Wave 110','Grom','Monkey','Dax']),
  ('yamaha', array['YBR125','YZF-R125','YZF-R15','YZF-R3','YZF-R6','YZF-R7','YZF-R1','MT-03','MT-07','MT-09','MT-10','MT-125','MT-15','XSR125','XSR155','XSR700','XSR900','Tracer 7','Tracer 9','Ténéré 700','FZ-S','FZ6','FZ1','XT660','WR250F','YZ250F','YZ450F','NMAX 125','NMAX 155','XMAX 125','XMAX 300','TMAX 560','Aerox 155','Jog','BWS','Neo''s','Crypton','Ray ZR','Drag Star','Bolt','V-Max']),
  ('suzuki', array['GSX-R125','GSX-R600','GSX-R750','GSX-R1000','GSX-S125','GSX-S750','GSX-S1000','GSX-8S','V-Strom 250','V-Strom 650','V-Strom 800DE','V-Strom 1050','SV650','Hayabusa','Bandit 650','Bandit 1250','Intruder','Boulevard M109R','DR-Z400','DR650','RM-Z450','Gixxer 150','Gixxer 250','GN125','GZ150','EN125','Burgman 125','Burgman 400','Address 110','Lets']),
  ('kawasaki', array['Ninja 125','Ninja 250','Ninja 400','Ninja 500','Ninja 650','Ninja 1000SX','Ninja ZX-6R','Ninja ZX-10R','Ninja ZX-14R','Ninja H2','Z125','Z400','Z500','Z650','Z650RS','Z900','Z900RS','Z1000','Z H2','Versys 300','Versys 650','Versys 1000','Vulcan S','Vulcan 900','Eliminator 500','W800','KLX150','KLX230','KLX300','KLR650','KX250','KX450']),
  ('bmw', array['G 310 R','G 310 GS','F 750 GS','F 800 GS','F 850 GS','F 900 R','F 900 XR','R 1200 GS','R 1250 GS','R 1300 GS','R 1250 RT','R nineT','R 18','S 1000 RR','S 1000 R','S 1000 XR','M 1000 RR','K 1600 GT','C 400 X','C 400 GT','CE 04']),
  ('ktm', array['125 Duke','200 Duke','250 Duke','390 Duke','690 Duke','790 Duke','890 Duke','990 Duke','1290 Super Duke R','RC 125','RC 390','390 Adventure','790 Adventure','890 Adventure','1290 Super Adventure','690 Enduro R','50 SX','85 SX','250 EXC','300 EXC','350 EXC-F','450 SX-F']),
  ('ducati', array['Monster','Monster 821','Monster 1200','Panigale V2','Panigale V4','Streetfighter V2','Streetfighter V4','Multistrada V2','Multistrada V4','Multistrada 1260','Scrambler Icon','Scrambler Full Throttle','Diavel','XDiavel','Hypermotard 950','SuperSport 950','DesertX']),
  ('harley-davidson', array['Iron 883','Iron 1200','Forty-Eight','Sportster S','Nightster','Street 750','Street Bob','Fat Bob','Fat Boy','Low Rider','Breakout','Softail Standard','Heritage Classic','Road King','Street Glide','Road Glide','Electra Glide','Pan America 1250','LiveWire']),
  ('bajaj', array['Boxer 150','Platina','CT 100','Pulsar 150','Pulsar 180','Pulsar 220F','Pulsar NS160','Pulsar NS200','Pulsar RS200','Pulsar N250','Dominar 250','Dominar 400','Avenger 160','Avenger 220']),
  ('lifan', array['LF125','KP150','KP200','KPR 200','KPT 200','KPS 200','X-Pect','Cityr 200']),
  ('kayo', array['KT125','TT125','K1','K2','K6','T2','T4']),
  ('cfmoto', array['150NK','250NK','300NK','450NK','650NK','800NK','250SR','300SR','450SR','450MT','650GT','700CL-X','800MT','Papio']),
  ('yadea', array['G5','C1S','DT3','E8S','T5','VFV','Keeness']),
  ('niu', array['NQi','MQi+','MQi GT','UQi','NGT','RQi']),
  ('racer', array['Magnum RC200','Panther RC250','Ranger RC200','Nitro RC250']),
  ('triumph', array['Speed 400','Scrambler 400 X','Trident 660','Daytona 660','Tiger 660 Sport','Street Triple','Speed Triple','Tiger 900','Tiger 1200','Street Twin','Speed Twin','Bonneville T100','Bonneville T120','Thruxton','Scrambler 1200','Rocket 3']),
  ('aprilia', array['RS 125','RS 457','RS 660','RSV4','Tuono 660','Tuono V4','Tuareg 660','Shiver 900','Dorsoduro 900','SX 125','RX 125','SR 50','SR GT 125','SR GT 200']),
  ('vespa', array['Primavera 50','Primavera 125','Sprint 125','LX 125','GTS 125','GTS 300','Elettrica']),
  ('piaggio', array['Zip 50','Fly 125','Typhoon 125','Liberty 125','Medley 125','Beverly 300','Beverly 400','MP3 300','MP3 500']),
  ('benelli', array['TNT 125','TNT 135','TNT 249S','BN 302','302S','Leoncino 250','Leoncino 500','Leoncino 800','TRK 251','TRK 502','TRK 502X','TRK 702','502C','752S','Imperiale 400']),
  ('tvs', array['Apache RTR 160','Apache RTR 200 4V','Apache RR 310','Raider 125','HLX 125','Star City','Sport','Jupiter','Ntorq 125']),
  ('hero', array['Splendor Plus','HF Deluxe','Glamour','Hunk','Xtreme 160R','XPulse 200','Karizma XMR','Maestro Edge','Pleasure']),
  ('royal-enfield', array['Classic 350','Bullet 350','Meteor 350','Hunter 350','Himalayan 411','Himalayan 450','Scram 411','Interceptor 650','Continental GT 650','Super Meteor 650','Shotgun 650']),
  ('husqvarna', array['Svartpilen 125','Svartpilen 401','Vitpilen 401','Svartpilen 701','Norden 901','TC 125','TE 300','FE 350','FE 450']),
  ('gasgas', array['EC 250','EC 300','MC 450F','ES 700','SM 700']),
  ('beta', array['RR 125','RR 300','Xtrainer 300','Alp 4.0']),
  ('sherco', array['SE 300','SEF 450']),
  ('loncin', array['LX125','LX150','LX200GY-3','LX250GY-3','LX300-6F']),
  ('zongshen', array['ZS125','ZS200GY-2','ZS250GY-3','RX1','RX3']),
  ('haojue', array['HJ125','KA150','DK150','DR160','TR150','NK150']),
  ('voge', array['300R','300AC','300 Rally','500R','525DSX','650DS','650DSX','900DSX','SR4 Max']),
  ('qj-motor', array['SRK 400','SRK 600','SRK 700','SRT 550','SRT 800','SRV 550']),
  ('zontes', array['ZT125-U','ZT155-U','ZT310-R','ZT310-T','ZT350-T','ZT350-D','ZT703F']),
  ('kove', array['321R','450 Rally','800X']),
  ('keeway', array['RKF 125','RKV 125','Superlight 125','K-Light 125','TX 125','Vieste 300']),
  ('motoland', array['Forester 200','XR250','WRX250','TT250','Blazer 250']),
  ('stels', array['Skif 50','Tactic 50','Trigger 50','Delta 200','Flame 200','Flex 250','Enduro 250']),
  ('sym', array['Orbit','Fiddle 125','Symphony 125','Jet 14','Wolf 125','NH-T 125','Joymax Z 300','Cruisym 300','Maxsym TL 500']),
  ('kymco', array['Agility 125','Like 125','People S 125','X-Town 300','Downtown 350','DTX 360','Xciting S 400','AK 550']),
  ('peugeot', array['Kisbee 50','Speedfight 50','Django 125','Tweet 125','Pulsion 125','Metropolis 400']),
  ('hyosung', array['RT125','GD250N','GT250R','GV250 Aquila','GT650R','GV650']),
  ('daelim', array['Delfino','Otello','Roadwin 125','Daystar 125','S1 125','VJF 250']),
  ('super-soco', array['TC','TC Max','TS','CPx','CUx','Wanderer']),
  ('segway', array['E110S','E125S','E300SE']),
  ('sur-ron', array['Light Bee X','Storm Bee','Ultra Bee']),
  ('talaria', array['Sting','XXX','Dragon']),
  ('indian', array['Scout','Scout Bobber','FTR 1200','Chief','Chief Dark Horse','Super Chief','Springfield','Chieftain','Roadmaster']),
  ('moto-guzzi', array['V7','V9','V85 TT','V100 Mandello','Stelvio','Audace','California 1400']),
  ('mv-agusta', array['Brutale 800','Dragster 800','F3 800','Superveloce','Turismo Veloce','Rush 1000','Enduro Veloce']),
  ('can-am', array['Ryker','Spyder F3','Spyder RT']),
  ('ural', array['M-72','Tourist','Gear Up']),
  ('dnepr', array['K-750','MT-11','MT-16']),
  ('izh', array['Planeta 5','Planeta Sport','Jupiter 5']),
  ('minsk', array['M-125','D4 125','C4 250','X 250','SCR 250','TRX 300']),
  ('jawa', array['350','350 Classic','638','42','Perak']),
  ('voskhod', array['3M'])
) as v(brand, models)
on conflict (brand, name) do nothing;

-- ---------- fill brand/model of existing listings from their title ----------
-- "Honda CB500X 2019" → brand Honda, model CB500X (longest matching names win).
-- Older titles that match nothing stay empty and still show their title.
update listings l set brand = b.name
from (
  select distinct on (l2.id) l2.id, mb.name
  from listings l2
  join moto_brands mb on lower(l2.title) = lower(mb.name) or lower(l2.title) like lower(mb.name) || ' %'
  where l2.brand is null
  order by l2.id, char_length(mb.name) desc
) b
where l.id = b.id;

update listings l set model = m.name
from (
  select distinct on (l2.id) l2.id, mm.name
  from listings l2
  join moto_brands mb on mb.name = l2.brand
  join moto_models mm on mm.brand = mb.id
  where l2.model is null
    and (lower(l2.title) = lower(mb.name || ' ' || mm.name)
         or lower(l2.title) like lower(mb.name || ' ' || mm.name) || ' %')
  order by l2.id, char_length(mm.name) desc
) m
where l.id = m.id;
