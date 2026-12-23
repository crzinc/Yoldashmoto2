import 'package:latlong2/latlong.dart';
import 'models.dart';

/// In-memory data used ONLY when the app runs without Supabase keys
/// (debug preview). Release builds refuse to start without a backend.
/// Phone numbers are non-routable on purpose.
class Demo {
  /// UI language at start-up, for the few demo texts that look like user
  /// content (forum posts, SOS comment).
  static String lang = 'az';
  static String tr(String az, String ru, String en) => switch (lang) { 'ru' => ru, 'en' => en, _ => az };

  static final bikes = <Bike>[
    Bike(
        id: 'b1',
        make: 'Honda',
        model: 'CB125F',
        year: 2022,
        cc: 125,
        plate: '10-AB-123',
        odometerKm: 11850,
        oilEveryKm: 3000,
        oilLastKm: 9100,
        insuranceUntil: DateTime.now().add(const Duration(days: 9)),
        inspectionUntil: DateTime.now().add(const Duration(days: 120))),
  ];

  static PublicProfile? profile(String id) => switch (id) {
        'd1' || 'd2' || 'd3' || 'd5' => PublicProfile(
            id: id,
            name: const {'d1': 'Elvin Məmmədov', 'd2': 'Nigar Əliyeva', 'd3': 'Rauf Həsənov', 'd5': 'Kamal Quliyev'}[id]!,
            username: const {'d1': 'elvin', 'd2': 'nigar', 'd3': 'rauf', 'd5': 'kamal'}[id],
            bio: tr('Hər həftəsonu yoldayam', 'Каждые выходные в пути', 'On the road every weekend'),
            friendState: 'friend',
            friends: 14,
            bikes: const [Bike(id: 'x1', make: 'Yamaha', model: 'MT-07', year: 2021, cc: 689)],
          ),
        _ => null,
      };

  static final mechanics = <MechanicInfo>[
    const MechanicInfo(
        id: 'm1',
        name: 'Kamran Usta',
        rating: 4.9,
        distKm: 0,
        kind: 'both',
        services: ['petrol'],
        area: 'Nizami',
        hours: '09:00–21:00',
        phone: '+994000000001',
        point: LatLng(40.4170, 49.8590),
        ordersDone: 214,
        skills: ['engine', 'chain', 'brakes', 'diagnostics'],
        brands: ['Honda', 'Yamaha', 'Bajaj'],
        priceFrom: 15,
        yearsExp: 12),
    const MechanicInfo(
        id: 'm2',
        name: 'Elvin Moto',
        rating: 4.7,
        distKm: 0,
        kind: 'mobile',
        services: ['petrol', 'electric'],
        area: 'Yasamal',
        phone: '+994000000002',
        point: LatLng(40.3990, 49.8420),
        ordersDone: 96,
        skills: ['electrics', 'battery', 'tires', 'chain'],
        brands: ['Yadea', 'Super Soco'],
        priceFrom: 10,
        yearsExp: 6),
    const MechanicInfo(
        id: 'm3',
        name: 'Garage 28',
        rating: 4.8,
        distKm: 0,
        kind: 'garage',
        services: ['electric'],
        online: false,
        area: '28 May',
        hours: '10:00–19:00',
        phone: '+994000000003',
        point: LatLng(40.3790, 49.8490),
        skills: ['electrics', 'battery', 'service'],
        priceFrom: 20,
        yearsExp: 4),
  ];

  static final tows = <TowInfo>[
    const TowInfo(
        id: 't1',
        name: 'MotoEvak Baku',
        distKm: 0,
        rating: 4.9,
        truckType: 'platform',
        priceLines: ['City · 25–35 ₼', 'Night · 40 ₼'],
        phone: '+994000000004',
        hours: '24/7',
        point: LatLng(40.4060, 49.8900),
        etaMin: 15,
        priceFrom: 25,
        priceKm: 1.5,
        maxBikes: 2),
    const TowInfo(
        id: 't2',
        name: 'Vusal Van',
        distKm: 0,
        rating: 4.6,
        truckType: 'van',
        priceLines: ['City · 20–30 ₼'],
        availableNow: false,
        phone: '+994000000005',
        point: LatLng(40.3880, 49.8200),
        etaMin: 30,
        priceFrom: 20,
        priceKm: 1.2),
  ];

  /// Catalog for the demo build (the real one lives in Supabase).
  static const motoBrands = <MotoBrand>[
    MotoBrand(id: 'honda', name: 'Honda', popular: true, models: ['CB125F', 'CB500X', 'PCX 125', 'Dio']),
    MotoBrand(id: 'yamaha', name: 'Yamaha', popular: true, models: ['MT-07', 'NMAX 155', 'YBR125']),
    MotoBrand(id: 'bajaj', name: 'Bajaj', popular: true, models: ['Boxer 150', 'Pulsar NS200']),
    MotoBrand(id: 'yadea', name: 'Yadea', models: ['G5', 'C1S']),
  ];

  static final listings = <Listing>[
    Listing(
        id: 'l1',
        title: 'Honda CB125F',
        city: 'Baku',
        priceAzn: 3150,
        year: 2022,
        mileage: 9800,
        cc: 125,
        fuelSystem: 'injector',
        strokes: 4,
        gearbox: 'manual',
        powerHp: 11,
        condition: 'used',
        accident: false,
        registered: true,
        type: 'moto',
        vipUntil: DateTime.now().add(const Duration(days: 5)),
        inspected: true,
        phone: '+994000000006',
        desc: 'One owner, serviced, new chain and tires.',
        createdAt: DateTime.now().subtract(const Duration(hours: 5))),
    Listing(
        id: 'l2',
        title: 'Yamaha NMAX 155',
        city: 'Baku',
        priceAzn: 4150,
        year: 2023,
        mileage: 4200,
        cc: 155,
        fuelSystem: 'injector',
        strokes: 4,
        gearbox: 'cvt',
        type: 'scooter',
        inspected: true,
        phone: '+994000000007',
        createdAt: DateTime.now().subtract(const Duration(days: 1))),
    Listing(
        id: 'l3',
        title: 'Tufan moped',
        city: 'Sumgait',
        priceAzn: 850,
        year: 2023,
        mileage: 6100,
        cc: 50,
        type: 'moped',
        phone: '+994000000008',
        createdAt: DateTime.now().subtract(const Duration(days: 2))),
    Listing(
        id: 'l4',
        title: 'Yadea G5',
        city: 'Baku',
        priceAzn: 2400,
        year: 2024,
        mileage: 1800,
        type: 'scooter',
        engine: 'electric',
        powerKw: 3,
        batteryV: 72,
        batteryAh: 32,
        batteryType: 'lithium',
        rangeKm: 70,
        chargeHours: 6,
        chargerIncluded: true,
        condition: 'used',
        accident: false,
        registered: false,
        phone: '+994000000009',
        createdAt: DateTime.now().subtract(const Duration(days: 3))),
  ];

  static final parts = <Part>[
    for (final (i, (m, c, t, p, cond, fits)) in [
      ('m1', 'carb', tr('Karbürator PZ27', 'Карбюратор PZ27', 'Carburetor PZ27'), 45, 'new', 'Honda CG125, CG150'),
      ('m1', 'chain', tr('Zəncir dəsti 428H', 'Комплект цепи 428H', 'Chain kit 428H'), 60, 'new', 'Bajaj Boxer 150'),
      ('m2', 'battery', tr('Akkumulyator 12V 7Ah', 'Аккумулятор 12V 7Ah', 'Battery 12V 7Ah'), 55, 'new', null),
      ('m1', 'brakes', tr('Ön əyləc kolodkaları', 'Передние колодки', 'Front brake pads'), 15, 'new', 'Yamaha YBR125'),
      ('m2', 'electrics', tr('Kontroller 72V', 'Контроллер 72V', 'Controller 72V'), 180, 'used', 'Super Soco TC'),
      ('m1', 'engine', tr('Silindr dəsti 150cc', 'ЦПГ 150cc', 'Cylinder kit 150cc'), 95, 'used', 'CG150'),
    ].indexed)
      Part(
          id: 'p${i + 1}',
          mechanicId: m,
          category: c,
          title: t,
          priceAzn: p,
          condition: cond,
          fits: fits,
          mechName: mechanics.firstWhere((e) => e.id == m).name,
          phone: mechanics.firstWhere((e) => e.id == m).phone,
          area: mechanics.firstWhere((e) => e.id == m).area,
          createdAt: DateTime.now().subtract(Duration(days: i))),
  ];

  static final sos = <SosEvent>[
    SosEvent(
        id: 's1',
        problemId: 'petrol',
        problemIds: const ['petrol'],
        point: const LatLng(40.4150, 49.8750),
        createdAt: DateTime.now().subtract(const Duration(minutes: 6)),
        comment: tr('Sahil yaxınlığında arxa təkər partladı', 'Пробил заднее колесо у Сахиля', 'Flat rear tyre near Sahil'),
        responders: 1),
  ];

  static final openOrders = <MechOrder>[
    MechOrder(
        id: 'o1',
        problemId: 'electric',
        problemIds: const ['electric'],
        status: OrderStatus.searching,
        createdAt: DateTime.now().subtract(const Duration(seconds: 30)),
        point: const LatLng(40.4120, 49.8610),
        bikeTitle: 'Honda CB125F',
        comment: 'Clicks but won’t start'),
  ];
}
