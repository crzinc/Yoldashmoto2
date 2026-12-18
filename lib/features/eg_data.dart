// Electro Garage — model data, as on electrogarage.az (assets/js/models.js).
// To change a price, colour or spec, edit this file only.
//
// Model texts (slogans, descriptions, spec rows, detail captions) are the
// shop's own Azerbaijani copy, kept as on the site.

class EgColor {
  final String name;
  final int hex;
  final String img;
  const EgColor(this.name, this.hex, this.img);
}

class EgDetail {
  final String img, title;
  const EgDetail(this.img, this.title);
}

class EgModel {
  final String id, slug, name, tag;

  /// Maker; most models are Super Soco.
  final String brand;
  final bool popular;
  final int price;

  /// Price before the current discount, when there is one.
  final int? oldPrice;
  final bool cashDiscount;

  /// Full charge time, e.g. "2 saat".
  final String charge;
  final String slogan, desc, long;
  final List<String> highlights;
  final List<EgColor> colors;
  final String banner;
  final List<String> gallery;
  final List<EgDetail> details;
  final int speed, range1;
  final int? range2, torque;
  final double power;
  final List<(String, String)> specs;
  const EgModel({
    required this.id,
    required this.slug,
    required this.name,
    required this.tag,
    this.brand = 'Super Soco',
    this.popular = false,
    required this.price,
    this.oldPrice,
    this.cashDiscount = false,
    required this.charge,
    required this.slogan,
    required this.desc,
    required this.long,
    this.highlights = const [],
    required this.colors,
    required this.banner,
    required this.gallery,
    required this.details,
    required this.speed,
    required this.range1,
    this.range2,
    required this.power,
    this.torque,
    required this.specs,
  });

  String get fullName => '$brand $name';

  /// Longest range (two batteries when the model takes them).
  int get range => range2 ?? range1;

  String get url => 'https://electrogarage.az/$slug/';
}

/// Asset path of an image from the site.
String egImg(String file) => 'assets/eg/$file';

const egModels = <EgModel>[
  EgModel(
    id: 'tc',
    slug: 'super-soco-tc',
    name: 'TC',
    tag: 'Retro · Classic',
    popular: true,
    price: 3900,
    cashDiscount: true,
    charge: '2 saat',
    slogan: 'Retro ruh. Elektrik ürəyi.',
    highlights: ['Bosch mühərrik', '0–100% cəmi 2 saat', '84V/10A adapter hədiyyə'],
    desc: 'Retro görünüş, elektrik ürəyi. Kafe-reyser xətləri ilə şəhərin ən stilli elektrik motosikleti. '
        'Bosch mühərriki, cəmi 2 saata tam şarj və bir batareya ilə 140 km, iki batareya ilə 280 km-ə qədər yürüş.',
    long: 'TC klassik motosiklet estetikasını müasir elektrik texnologiyası ilə birləşdirir. Dairəvi LED fara, retro panel '
        'və alçaq, rahat oturacaq onu şəhərdə ən çox diqqət çəkən modellərdən birinə çevirir. Etibarlı Bosch mühərriki ilə '
        'təchiz olunub. TC ən sürətli şarj olan modellərimizdəndir: hədiyyə verilən 84V/10A adapterlə batareya 0-dan '
        '100%-ə cəmi 2 saata dolur. Çıxarılan batareyanı evdə adi rozetkadan şarj edə bilərsiniz. İkinci batareya ilə '
        'yürüş 280 km-ə qədər artır.',
    colors: [
      EgColor('Qara', 0xFF1B1B1B, 'tc-cut.webp'),
      EgColor('Ağ', 0xFFF2F2F2, 'tc-cut-white.webp'),
      EgColor('Yaşıl', 0xFF24573A, 'tc-cut-green.webp'),
    ],
    banner: 'tc-banner.webp',
    gallery: ['tc-banner.webp', 'tc-design.webp', 'tc-ride.webp', 'tc-perf.webp', 'tc-ergo.webp', 'tc-battery.webp', 'tc-susp.webp'],
    details: [
      EgDetail('tc-d1.webp', 'Rəqəmsal panel'),
      EgDetail('tc-d2.webp', 'Dairəvi LED fara'),
      EgDetail('tc-d3.webp', 'Retro dizayn'),
      EgDetail('tc-d4.webp', 'LED arxa işıq'),
    ],
    speed: 75,
    range1: 140,
    range2: 280,
    power: 3.5,
    torque: 138,
    specs: [
      ('Mühərrik', 'Bosch'),
      ('Nominal güc', '2.5 kW (2500 W)'),
      ('Maksimum güc', '3.5 kW'),
      ('Fırlanma momenti', '138 Nm'),
      ('Maksimum sürət', '75 km/saat'),
      ('Yürüş (1 batareya)', '140 km*'),
      ('Yürüş (2 batareya)', '280 km*'),
      ('Batareya', '72V / 24Ah (1 və ya 2 ədəd)'),
      ('Şarj vaxtı (0–100%)', '2 saat'),
      ('Şarj adapteri', '84V / 10A — hədiyyə'),
      ('Dırmanma bucağı', '20°'),
      ('Çəki (batareyasız)', '73 kg'),
      ('Oturacaq hündürlüyü', '805 mm'),
      ('Ölçülər (U×E×H)', '1924 × 710 × 1098 mm'),
    ],
  ),
  EgModel(
    id: 'tsx',
    slug: 'super-soco-tsx',
    name: 'TSx',
    tag: 'Urban · Commuter',
    popular: true,
    price: 3900,
    cashDiscount: true,
    charge: '2 saat',
    slogan: 'Şəhər sənindir.',
    highlights: ['Bosch mühərrik', '0–100% cəmi 2 saat', '84V/10A adapter hədiyyə'],
    desc: 'Gündəlik şəhər həyatı üçün yaradılıb: yüngül, çevik və çox qənaətli. Bosch mühərriki, cəmi 2 saata tam şarj, '
        'iki batareya ilə 280 km-ə qədər yürüş. Tıxacda rahat manevr, parkda problem yox, cibə yük yox.',
    long: 'TSx gündəlik yollar üçün ideal yoldaşdır: işə, dərsə, görüşə. Müasir, iti xətləri, LED işıqlandırması və yüngül '
        'gövdəsi ilə tıxacda rahat hərəkət edir, hər yerdə asanlıqla park olunur. Bosch mühərriki ilə təchiz olunub və ən '
        'sürətli şarj olan modellərimizdəndir: hədiyyə verilən 84V/10A adapterlə 0-dan 100%-ə cəmi 2 saat. İki batareya '
        'ilə 280 km-ə qədər yürüş — bir həftəlik şəhər yolu bir şarjla.',
    colors: [
      EgColor('Sarı', 0xFFFFCB03, 'tsx-cut.webp'),
      EgColor('Qırmızı', 0xFFC8102E, 'tsx-cut-red.webp'),
      EgColor('Qara', 0xFF1B1B1B, 'tsx-cut-black.webp'),
    ],
    banner: 'tsx-banner.webp',
    gallery: ['tsx-banner.webp', 'tsx-design.webp', 'tsx-ride.webp', 'tsx-perf.webp', 'tsx-ergo.webp', 'tsx-battery.webp', 'tsx-susp.webp'],
    details: [
      EgDetail('tsx-d1.webp', 'LED fara'),
      EgDetail('tsx-d2.webp', 'İti, müasir xətlər'),
      EgDetail('tsx-d3.webp', 'Dizayn detalları'),
      EgDetail('tsx-d4.webp', 'Disk əyləc'),
    ],
    speed: 75,
    range1: 140,
    range2: 280,
    power: 3.5,
    torque: 138,
    specs: [
      ('Mühərrik', 'Bosch'),
      ('Nominal güc', '2.5 kW (2500 W)'),
      ('Maksimum güc', '3.5 kW'),
      ('Fırlanma momenti', '138 Nm'),
      ('Maksimum sürət', '75 km/saat'),
      ('Yürüş (1 batareya)', '140 km*'),
      ('Yürüş (2 batareya)', '280 km*'),
      ('Batareya', '72V / 24Ah × 2'),
      ('Şarj vaxtı (0–100%)', '2 saat'),
      ('Şarj adapteri', '84V / 10A — hədiyyə'),
      ('Dırmanma bucağı', '20°'),
      ('Çəki (batareyasız)', '73 kg'),
      ('Oturacaq hündürlüyü', '810 mm'),
      ('Ölçülər (U×E×H)', '1895 × 703 × 1066 mm'),
    ],
  ),
  EgModel(
    id: 'tcmax',
    slug: 'super-soco-tc-max',
    name: 'TC Max',
    tag: 'Café Racer',
    price: 7500,
    charge: '4.5 saat',
    slogan: 'Ailənin ən sürətlisi.',
    desc: 'Ailənin ən sürətlisi və ən güclüsü. Klassik kafe-reyser ruhu: 110 km/saat, 230 Nm və 72V/45Ah batareya ilə '
        '140 km yürüş — gündəlik şəhər yolları və həftəsonu gəzintiləri üçün çevik, dinamik və stilli seçim.',
    long: 'TC Max kafe-reyser klassikasını yeni səviyyəyə qaldırır: 110 km/saat maksimum sürət, 230 Nm fırlanma momenti '
        'və böyük 72V/45Ah batareya. Xüsusi tikişli oturacaq, spitsli təkərlər və retro panel onu həm sürətli, həm də son '
        'dərəcə stilli edir.',
    colors: [EgColor('Qara', 0xFF1B1B1B, 'tcmax-cut.webp')],
    banner: 'tcmax-perf.webp',
    gallery: ['tcmax-perf.webp', 'tcmax-design.webp', 'tcmax-ride.webp', 'tcmax-battery.webp', 'tcmax-ergo.webp', 'tcmax-susp.webp'],
    details: [
      EgDetail('tcmax-d1.webp', 'Retro panel'),
      EgDetail('tcmax-d2.webp', 'Dairəvi LED fara'),
      EgDetail('tcmax-d3.webp', 'Xüsusi tikişli oturacaq'),
      EgDetail('tcmax-d4.webp', 'Spitsli təkərlər'),
    ],
    speed: 110,
    range1: 140,
    power: 5.1,
    torque: 230,
    specs: [
      ('Nominal güc', '3.9 kW'),
      ('Maksimum güc', '5.1 kW'),
      ('Fırlanma momenti', '230 Nm'),
      ('Maksimum sürət', '110 km/saat'),
      ('Yürüş', '140 km*'),
      ('Batareya', '72V / 45Ah'),
      ('Tam şarj', '4.5 saat'),
      ('Dırmanma bucağı', '20°'),
      ('Çəki (batareyasız)', '79 kg'),
      ('Oturacaq hündürlüyü', '805 mm'),
    ],
  ),
  EgModel(
    id: 'tssh',
    slug: 'super-soco-ts-street-hunter',
    name: 'TS Street Hunter',
    tag: 'Sport · Naked',
    price: 6500,
    charge: '3.5 saat',
    slogan: 'Küçələrin ovçusu.',
    desc: 'Sport naked xarakteri: 130 Nm fırlanma momenti, 80 km/saat maksimum sürət və aqressiv, iti xətlər. Şəhərdə də, '
        'şəhərdən kənarda da özünü əsl motosiklet kimi aparır.',
    long: 'TS Street Hunter sport naked üslubunda yaradılıb: aqressiv ön görünüş, rəngli TFT ekran və güclü dartı. İki '
        'batareya ilə 220 km-ə qədər yürüş. Diqqət çəkmək istəyənlər üçün.',
    colors: [
      EgColor('Qırmızı', 0xFFC8102E, 'tssh-cut.webp'),
      EgColor('Qara', 0xFF1B1B1B, 'tssh-cut-black.webp'),
    ],
    banner: 'tssh-banner.webp',
    gallery: ['tssh-banner.webp', 'tssh-design.webp', 'tssh-ride.webp', 'tssh-perf.webp', 'tssh-ergo.webp', 'tssh-aero.webp', 'tssh-susp.webp'],
    details: [
      EgDetail('tssh-d1.webp', 'Rəngli TFT ekran'),
      EgDetail('tssh-d2.webp', 'Aqressiv ön görünüş'),
      EgDetail('tssh-d3.webp', 'Sport dizayn'),
      EgDetail('tssh-d4.webp', 'Arxa görünüş'),
    ],
    speed: 80,
    range1: 110,
    range2: 220,
    power: 3.5,
    torque: 130,
    specs: [
      ('Mühərrik gücü', '3.5 kW (3500 W)'),
      ('Fırlanma momenti', '130 Nm'),
      ('Maksimum sürət', '80 km/saat'),
      ('Yürüş (1 batareya)', '110 km*'),
      ('Yürüş (2 batareya)', '220 km*'),
      ('Batareya', '60V / 32Ah (2 ədəd)'),
      ('Tam şarj', '3.5 saat'),
      ('Dırmanma bucağı', '20°'),
      ('Oturacaq hündürlüyü', '750 mm'),
      ('Ölçülər (U×E×H)', '2064 × 780 × 1120 mm'),
    ],
  ),
  EgModel(
    id: 'tcw',
    slug: 'super-soco-tc-wanderer',
    name: 'TC Wanderer',
    tag: 'Scrambler',
    price: 6500,
    charge: '3.5 saat',
    slogan: 'Asfalt bitəndə başlayır.',
    desc: 'Əsl elektrik skrembler. Asfalt bitəndə dayanmır — 80 km/saat sürət, 130 Nm moment və iki batareya ilə 220 km-ə '
        'qədər yürüş. Macəra sevənlər üçün.',
    long: 'TC Wanderer skrembler ruhunu daşıyır: geniş sükan, möhkəm asqı və cəsur dizayn. Şəhər küçələrində də, torpaq '
        'yollarda da inamla hərəkət edir. İki batareya ilə 220 km-ə qədər yürüş, səssiz və təmiz sürüş — macəra sevənlər '
        'üçün.',
    colors: [
      EgColor('Ağ', 0xFFF2F2F2, 'tcw-cut.webp'),
      EgColor('Qara', 0xFF1B1B1B, 'tcw-cut-black.webp'),
    ],
    banner: 'tcw-banner.webp',
    gallery: ['tcw-banner.webp', 'tcw-design.webp', 'tcw-perf.webp', 'tcw-ergo.webp', 'tcw-battery.webp'],
    details: [
      EgDetail('tcw-d1.webp', 'Dairəvi panel'),
      EgDetail('tcw-d2.webp', 'LED fara'),
      EgDetail('tcw-d3.webp', 'Skrembler dizayn'),
      EgDetail('tcw-d4.webp', 'Disk əyləc'),
    ],
    speed: 80,
    range1: 110,
    range2: 220,
    power: 3.5,
    torque: 130,
    specs: [
      ('Mühərrik gücü', '3.5 kW (3500 W)'),
      ('Fırlanma momenti', '130 Nm'),
      ('Maksimum sürət', '80 km/saat'),
      ('Yürüş (1 batareya)', '110 km*'),
      ('Yürüş (2 batareya)', '220 km*'),
      ('Batareya', '60V / 32Ah (2 ədəd)'),
      ('Tam şarj', '3.5 saat'),
      ('Dırmanma bucağı', '20°'),
      ('Çəki (batareyasız)', '89 kg'),
      ('Oturacaq hündürlüyü', '770 mm'),
    ],
  ),
  EgModel(
    id: 'mnk3',
    slug: 'luyuan-mnk3',
    brand: 'Luyuan',
    name: 'MNK3',
    tag: 'Scooter · Şəhər',
    price: 2000,
    oldPrice: 2600,
    charge: '4 saat',
    slogan: 'Şəhər üçün sərfəli skuter.',
    desc: 'Luyuan MNK3 — gündəlik şəhər yolları üçün sərfəli tam elektrik skuter. 1500 W yağ soyutmalı mühərrik, '
        '72V/30Ah LiFePO4 batareya, 50 km/saat sürət və bir şarjla 100 km-ə qədər yürüş.',
    long: 'Luyuan MNK3 şəhərdə gündəlik hərəkət üçün yaradılmış tam elektrik skuterdir. 1500 W gücündə yağ soyutmalı '
        'mühərrik, uzunömürlü 72V/30Ah LiFePO4 (litium-dəmir-fosfat) batareya və bir şarjla 100 km-ə qədər yürüş. '
        'Ön disk əyləc, hidravlik asqılar, LED işıqlandırma, LCD displey və oğurluq əleyhinə siqnalizasiya ilə təchiz '
        'olunub. 100 km yolun şarj xərci cəmi 17 qəpikdir.',
    colors: [EgColor('Mavi', 0xFF2B6A80, 'mnk3-cut.webp')],
    banner: 'mnk3-banner.webp',
    gallery: ['mnk3-banner.webp', 'mnk3-side.webp', 'mnk3-front.webp'],
    details: [],
    speed: 50,
    range1: 100,
    power: 1.5,
    specs: [
      ('Mühərrik', '72V 1500 W, yağ soyutmalı'),
      ('Maksimum sürət', '50 km/saat'),
      ('Yürüş', '100 km-ə qədər*'),
      ('Batareya', '72V / 30Ah LiFePO4'),
      ('Tam şarj', '4 saat'),
      ('Ön əyləc', 'Disk'),
      ('Asqı', 'Hidravlik (ön alüminium)'),
      ('İşıqlar / ekran', 'LED / LCD'),
      ('Siqnalizasiya', 'Var'),
      ('Dırmanma bucağı', '17°'),
      ('Klirens', '155 mm'),
      ('Təkər bazası', '1330 mm'),
      ('Çəki', '120 kg'),
      ('Ölçülər (U×E×H)', '1825 × 723 × 1089 mm'),
    ],
  ),
  EgModel(
    id: 'mnw8',
    slug: 'luyuan-mnw8',
    brand: 'Luyuan',
    name: 'MNW8',
    tag: 'Scooter · Şəhər',
    price: 2000,
    oldPrice: 2600,
    charge: '4 saat',
    slogan: 'Yüngül, çevik, qənaətli.',
    desc: 'Luyuan MNW8 — yüngül və çevik tam elektrik skuter. 1200 W yağ soyutmalı mühərrik, 72V/30Ah LiFePO4 '
        'batareya, 60 km/saat sürət və bir şarjla 90–100 km yürüş.',
    long: 'Luyuan MNW8 şəhər tıxacında rahat manevr üçün yüngül və çevik skuterdir. 1200 W yağ soyutmalı mühərrik '
        '60 km/saata qədər sürət verir, 72V/30Ah LiFePO4 batareya ilə bir şarjla 90–100 km yol gedir. Ön disk əyləc, '
        'hidravlik asqılar, LED işıqlar və LCD displey. 100 km yolun şarj xərci cəmi 17 qəpikdir.',
    colors: [EgColor('Qara', 0xFF1B1B1B, 'mnw8-cut.webp')],
    banner: 'mnw8-banner.webp',
    gallery: ['mnw8-banner.webp', 'mnw8-front.webp'],
    details: [],
    speed: 60,
    range1: 100,
    power: 1.2,
    specs: [
      ('Mühərrik', '72V 1200 W, yağ soyutmalı'),
      ('Maksimum sürət', '60 km/saat'),
      ('Yürüş', '90–100 km*'),
      ('Batareya', '72V / 30Ah LiFePO4'),
      ('Tam şarj', '4 saat'),
      ('Ön əyləc', 'Disk'),
      ('Asqı', 'Hidravlik (ön alüminium)'),
      ('İşıqlar / ekran', 'LED / LCD'),
      ('Dırmanma bucağı', '15°'),
      ('Klirens', '140 mm'),
      ('Təkər bazası', '1320 mm'),
      ('Çəki', '115 kg'),
      ('Ölçülər (U×E×H)', '1820 × 720 × 1095 mm'),
    ],
  ),
];

EgModel? egModelById(String id) {
  for (final m in egModels) {
    if (m.id == id) return m;
  }
  return null;
}

/// Comparison table rows (label, value per model), as on the home page.
/// Rows the site shows only for some models use "—".
const egCompareBattery = {
  'tc': '72V / 24Ah (1 və ya 2 ədəd)',
  'tsx': '72V / 24Ah × 2',
  'tcmax': '72V / 45Ah',
  'tssh': '60V / 32Ah (2 ədəd)',
  'tcw': '60V / 32Ah (2 ədəd)',
};
const egCompareSeat = {'tc': '805 mm', 'tsx': '810 mm', 'tcmax': '805 mm', 'tssh': '750 mm', 'tcw': '770 mm'};

/// "Why electric" cards (icon key, title, text), Azerbaijani copy of the shop.
const egWhy = <(String, String, String)>[
  ('battery', 'Çıxarılan batareya',
      'Batareyanı çıxarıb evdə, ofisdə — adi rozetkadan şarj edə bilərsən. Yanacaq doldurma məntəqəsinə ehtiyac yoxdur.'),
  ('tools', 'Minimal baxım',
      'Yağ dəyişmək, filtr, şam yoxdur. Elektrik mühərrikində daha az hərəkət edən hissə — daha az xərc.'),
  ('parts', 'Servis və ehtiyat hissələri',
      'Təklif etdiyimiz bütün modellərin ehtiyat hissələri bazası və satış sonrası servisi bizdə mövcuddur.'),
  ('leaf', 'Səssiz və təmiz', 'Nə səs-küy, nə egzoz qazı. Şəhəri səssizcə kəşf et, ətraf mühitə qayğı göstər.'),
  ('bolt', 'Ani dartı', 'Elektrik mühərriki maksimum fırlanma momentini dərhal verir — svetoforda ilk sən çıxırsan.'),
];

/// FAQ of the home page (question, answer), Azerbaijani copy of the shop.
const egFaq = <(String, String)>[
  ('Bakıda Super Soco elektrik motosikletinin qiyməti nə qədərdir?',
      'Super Soco TC və TSx — 3 900 ₼ (nağd alışda endirim olur), TS Street Hunter və TC Wanderer — 6 500 ₼, TC Max — 7 500 ₼.'),
  ('Elektrik motosiklet neçə saata şarj olur?',
      'Super Soco TC və TSx ən sürətli şarj olan modellərdir: hədiyyə verilən 84V/10A adapterlə 0-dan 100%-ə cəmi 2 saat. '
          'TS Street Hunter və TC Wanderer 3.5 saata, TC Max 4.5 saata tam şarj olur.'),
  ('Bir şarjla neçə km getmək olar?',
      'TC və TSx bir batareya ilə 140 km, iki batareya ilə 280 km-ə qədər; TC Max 140 km; TS Street Hunter və TC Wanderer '
          'bir batareya ilə 110 km, iki batareya ilə 220 km-ə qədər gedir.'),
  ('Batareyanı evdə şarj etmək olar?',
      'Bəli. Batareya çıxarılandır, evdə və ya ofisdə adi rozetkadan şarj edilir — yanacaqdoldurma məntəqəsinə ehtiyac yoxdur.'),
  ('Çatdırılma və qaytarma necədir?',
      'Bakı daxili çatdırılma 50 ₼-dir, Bakıdan kənara qiymət ünvana görə zəng və ya WhatsApp ilə razılaşdırılır. '
          'Motosikleti mağazamızdan özünüz də götürə bilərsiniz. Satılmış motosiklet geri qaytarılmır, ona görə almadan '
          'öncə test sürüşü etməyi tövsiyə edirik.'),
  ('Test sürüşü və servis varmı?',
      'Bəli. Bakı, Xətai rayonu, Həzi Aslanov qəsəbəsində (7-ci dairəvi) test sürüşü edə bilərsiniz. Electro Garage ehtiyat '
          'hissələri və satış sonrası servis təqdim edir. Gəlməzdən öncə +994 99 766 66 76 nömrəsinə zəng edin.'),
];

/// Savings calculator of the site: petrol bike 3.5 L/100 km, electric
/// 4.5 kWh/100 km at 0.10 ₼/kWh, 365 days. Returns (petrol, electric) ₼/year.
(int, int) egYearlyCost({required int dailyKm, required double fuelPrice}) {
  final km = dailyKm * 365;
  final petrol = km / 100 * 3.5 * fuelPrice;
  final electric = km / 100 * 4.5 * 0.10;
  return (petrol.round(), electric.round());
}
