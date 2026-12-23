import 'package:latlong2/latlong.dart';

enum UserRole { rider, mechanic, tow, admin }

enum SosStatus { active, responded, resolved, expired, escalated }

enum OrderStatus {
  created,
  searching,
  noMechanic,
  accepted,
  onTheWay,
  arrived,
  inProgress,
  completed,
  closed,
  cancelled,
  dispute,
}

extension OrderStatusX on OrderStatus {
  /// Order still needs attention from rider or mechanic.
  bool get isLive => const {
        OrderStatus.created,
        OrderStatus.searching,
        OrderStatus.accepted,
        OrderStatus.onTheWay,
        OrderStatus.arrived,
        OrderStatus.inProgress,
        OrderStatus.completed,
      }.contains(this);

  bool get hasMechanic => const {
        OrderStatus.accepted,
        OrderStatus.onTheWay,
        OrderStatus.arrived,
        OrderStatus.inProgress,
        OrderStatus.completed,
      }.contains(this);

  static OrderStatus parse(String? s) {
    for (final v in OrderStatus.values) {
      if (v.name == s) return v;
    }
    return OrderStatus.searching;
  }
}

SosStatus parseSosStatus(String? s) {
  for (final v in SosStatus.values) {
    if (v.name == s) return v;
  }
  return SosStatus.active;
}

class Bike {
  final String id, make, model;
  final int year;
  final int? cc;
  final String? plate, color;

  /// Service reminders: odometer now, oil change interval and the odometer
  /// at the last change, insurance and technical inspection end dates.
  final int? odometerKm, oilEveryKm, oilLastKm;
  final DateTime? insuranceUntil, inspectionUntil;
  final String? photoUrl;
  const Bike(
      {required this.id,
      required this.make,
      required this.model,
      required this.year,
      this.cc,
      this.plate,
      this.color,
      this.odometerKm,
      this.oilEveryKm,
      this.oilLastKm,
      this.insuranceUntil,
      this.inspectionUntil,
      this.photoUrl});

  Bike withName(String make, String model) => Bike(
      id: id, make: make, model: model, year: year, cc: cc, plate: plate, color: color,
      odometerKm: odometerKm, oilEveryKm: oilEveryKm, oilLastKm: oilLastKm,
      insuranceUntil: insuranceUntil, inspectionUntil: inspectionUntil, photoUrl: photoUrl);

  /// Km left to the next oil change (negative = overdue), when all is known.
  int? get oilLeftKm =>
      odometerKm != null && oilEveryKm != null && oilLastKm != null ? oilLastKm! + oilEveryKm! - odometerKm! : null;

  /// What needs attention: (kind, value) — kind oil/insurance/inspection,
  /// value km left for oil, days left for the dates (negative = overdue).
  List<(String, int)> get reminders {
    final today = DateTime.now();
    int days(DateTime d) => DateTime(d.year, d.month, d.day).difference(DateTime(today.year, today.month, today.day)).inDays;
    return [
      if (oilLeftKm != null && oilLeftKm! <= 300) ('oil', oilLeftKm!),
      if (insuranceUntil != null && days(insuranceUntil!) <= 14) ('insurance', days(insuranceUntil!)),
      if (inspectionUntil != null && days(inspectionUntil!) <= 14) ('inspection', days(inspectionUntil!)),
    ];
  }

  String get title => '$make $model';
  String get subtitle => [
        '$year',
        if (cc != null) '$cc cc',
        if (plate != null && plate!.isNotEmpty) plate,
        if (color != null && color!.isNotEmpty) color,
      ].join(' · ');
}

/// What signed-in people see of each other (RPC public_profile): never the
/// phone, plate or place.
class PublicProfile {
  final String id, name, role;
  final String? username, photoUrl, bio, mechanicId, towId;

  /// 'friend' | 'incoming' | 'outgoing' | null
  final String? friendState;
  final List<String> photos;
  final List<Bike> bikes;
  final int friends;
  const PublicProfile({
    required this.id,
    required this.name,
    this.role = 'rider',
    this.username,
    this.photoUrl,
    this.bio,
    this.mechanicId,
    this.towId,
    this.friendState,
    this.photos = const [],
    this.bikes = const [],
    this.friends = 0,
  });
}

class SosEvent {
  final String id, problemId;
  final String? senderId;
  final List<String> problemIds;
  final String? comment, landmark;
  final bool canMove;
  final LatLng point;
  final DateTime createdAt;
  final SosStatus status;
  final int responders;
  final double? distKm;
  final List<String> photos;

  /// The one mechanic / tow operator coming (others no longer see it).
  final String? mechTaken, towTaken;
  const SosEvent({
    required this.id,
    required this.problemId,
    this.senderId,
    this.problemIds = const [],
    required this.point,
    required this.createdAt,
    this.comment,
    this.landmark,
    this.canMove = true,
    this.status = SosStatus.active,
    this.responders = 0,
    this.distKm,
    this.photos = const [],
    this.mechTaken,
    this.towTaken,
  });

  /// All selected problems (fallback to legacy single problemId).
  List<String> get allProblems =>
      problemIds.isEmpty ? [problemId] : problemIds;

  /// Taken by another helper of [kind] ('mechanic' | 'tow'; null = rider).
  bool takenFor(String? kind, String? me) {
    final who = switch (kind) { 'mechanic' => mechTaken, 'tow' => towTaken, _ => null };
    return who != null && who != me;
  }

  bool get open =>
      status == SosStatus.active || status == SosStatus.responded;

  SosEvent copyWith({SosStatus? status, int? responders, double? distKm}) =>
      SosEvent(
        id: id,
        problemId: problemId,
        senderId: senderId,
        problemIds: problemIds,
        point: point,
        createdAt: createdAt,
        comment: comment,
        landmark: landmark,
        canMove: canMove,
        status: status ?? this.status,
        responders: responders ?? this.responders,
        distKm: distKm ?? this.distKm,
        photos: photos,
        mechTaken: mechTaken,
        towTaken: towTaken,
      );
}

class MechanicInfo {
  final String id, name;
  final String? ownerId;
  final double rating;
  final double distKm;
  final List<String> services;
  final bool online, availableNow, verified;
  final String kind; // mobile | garage | both
  final String? area, phone, hours, photoUrl, note;
  final LatLng? point;
  final int ordersDone;
  final DateTime? topUntil;

  /// What they fix (mechSkills) and which makes they know best.
  final List<String> skills, brands;
  final int? priceFrom, yearsExp;
  const MechanicInfo({
    required this.id,
    required this.name,
    this.ownerId,
    required this.rating,
    required this.distKm,
    required this.services,
    this.online = true,
    this.availableNow = true,
    this.verified = true,
    this.kind = 'garage',
    this.area,
    this.phone,
    this.hours,
    this.photoUrl,
    this.note,
    this.point,
    this.ordersDone = 0,
    this.topUntil,
    this.skills = const [],
    this.brands = const [],
    this.priceFrom,
    this.yearsExp,
  });

  /// Paid "TOP": first in the directory, with a badge.
  bool get top => topUntil != null && topUntil!.isAfter(DateTime.now());
}

/// Mechanic's own profile (any status), for the mechanic workspace.
class MechProfile {
  final String id;
  final String status; // unpaid|approved|rejected|suspended
  final String? statusReason;
  final String kind, displayName;
  final List<String> services;
  final String? area, hours, phone, note, photoUrl;
  final LatLng? addr;
  final bool online;
  final double radiusKm;
  final DateTime? topUntil;
  final List<String> skills, brands;
  final int? priceFrom, yearsExp;
  const MechProfile({
    required this.id,
    required this.status,
    this.statusReason,
    required this.kind,
    required this.displayName,
    required this.services,
    this.area,
    this.hours,
    this.phone,
    this.note,
    this.photoUrl,
    this.addr,
    this.online = false,
    this.radiusKm = 10,
    this.topUntil,
    this.skills = const [],
    this.brands = const [],
    this.priceFrom,
    this.yearsExp,
  });
  bool get approved => status == 'approved';
  bool get top => topUntil != null && topUntil!.isAfter(DateTime.now());
}

class TowInfo {
  final String id, name;
  final String? ownerId;
  final double distKm, rating;
  final List<String> priceLines;
  final bool availableNow, verified, suspended;
  final String? phone, area, truckType, hours;
  final LatLng? point;
  final DateTime? topUntil;

  /// Typical arrival (minutes), starting price (₼), price per km, bikes per trip.
  final int? etaMin, priceFrom, maxBikes;
  final double? priceKm;
  const TowInfo({
    required this.id,
    required this.name,
    this.ownerId,
    required this.distKm,
    required this.rating,
    required this.priceLines,
    this.availableNow = true,
    this.verified = true,
    this.suspended = false,
    this.phone,
    this.area,
    this.truckType,
    this.hours,
    this.point,
    this.topUntil,
    this.etaMin,
    this.priceFrom,
    this.maxBikes,
    this.priceKm,
  });

  bool get top => topUntil != null && topUntil!.isAfter(DateTime.now());
}

class Listing {
  final String id, title, city;
  final String? sellerId;
  final int priceAzn, year, mileage;
  final String type; // moto | moped | scooter
  final String engine; // petrol | electric
  final bool inspected;

  /// Unpublished by an admin (only the seller and admins see it).
  final bool blocked;
  final String? desc, phone, color;
  final List<String> photos;
  final DateTime? createdAt;

  /// Picked from the catalog (null on listings made before the catalog or
  /// by older app versions; those show only [title]).
  final String? brand, model;

  /// Paid placement: VIP until [vipUntil]; boosted (lifted above the
  /// regular "newest" feed) until [boostUntil]; [bumpedAt] = last purchase.
  final DateTime? vipUntil, boostUntil, bumpedAt;

  // Electric.
  final double? powerKw, chargeHours;
  final int? batteryV, batteryAh, rangeKm;
  final String? batteryType; // lithium | lifepo4 | gel
  final bool? chargerIncluded;

  // Petrol.
  final int? cc, strokes, powerHp;
  final String? fuelSystem; // carb | injector
  final String? gearbox; // manual | cvt | semi

  // Both.
  final String? condition; // new | used
  final bool? accident, registered;

  const Listing({
    required this.id,
    required this.title,
    required this.city,
    this.sellerId,
    required this.priceAzn,
    required this.year,
    required this.mileage,
    required this.type,
    this.engine = 'petrol',
    this.cc,
    this.vipUntil,
    this.boostUntil,
    this.bumpedAt,
    this.inspected = false,
    this.blocked = false,
    this.desc,
    this.phone,
    this.color,
    this.photos = const [],
    this.createdAt,
    this.brand,
    this.model,
    this.powerKw,
    this.chargeHours,
    this.batteryV,
    this.batteryAh,
    this.rangeKm,
    this.batteryType,
    this.chargerIncluded,
    this.strokes,
    this.powerHp,
    this.fuelSystem,
    this.gearbox,
    this.condition,
    this.accident,
    this.registered,
  });

  bool get electric => engine == 'electric';

  bool get vip => vipUntil != null && vipUntil!.isAfter(DateTime.now());

  bool get boosted => boostUntil != null && boostUntil!.isAfter(DateTime.now());

  /// Position in "newest": a boost lifts the listing as if just posted.
  DateTime get sortAt => bumpedAt ?? createdAt ?? DateTime(0);

  Listing copyWith({DateTime? vipUntil, DateTime? boostUntil, DateTime? bumpedAt}) => Listing(
        id: id,
        title: title,
        city: city,
        sellerId: sellerId,
        priceAzn: priceAzn,
        year: year,
        mileage: mileage,
        type: type,
        engine: engine,
        cc: cc,
        vipUntil: vipUntil ?? this.vipUntil,
        boostUntil: boostUntil ?? this.boostUntil,
        bumpedAt: bumpedAt ?? this.bumpedAt,
        inspected: inspected,
        blocked: blocked,
        desc: desc,
        phone: phone,
        color: color,
        photos: photos,
        createdAt: createdAt,
        brand: brand,
        model: model,
        powerKw: powerKw,
        chargeHours: chargeHours,
        batteryV: batteryV,
        batteryAh: batteryAh,
        rangeKm: rangeKm,
        batteryType: batteryType,
        chargerIncluded: chargerIncluded,
        strokes: strokes,
        powerHp: powerHp,
        fuelSystem: fuelSystem,
        gearbox: gearbox,
        condition: condition,
        accident: accident,
        registered: registered,
      );
}

class MechOrder {
  final String id, problemId;
  final List<String> problemIds;
  final OrderStatus status;
  final MechanicInfo? mechanic;
  final String? mechanicId, riderId;
  final DateTime createdAt;
  final int priceAzn;
  final int? priceFinal;
  final LatLng? point;
  final double radiusKm;
  final String? comment, landmark, bikeTitle, cancelReason;
  final double? distKm;
  const MechOrder({
    required this.id,
    required this.problemId,
    this.problemIds = const [],
    required this.status,
    required this.createdAt,
    this.mechanic,
    this.mechanicId,
    this.riderId,
    this.priceAzn = 15,
    this.priceFinal,
    this.point,
    this.radiusKm = 10,
    this.comment,
    this.landmark,
    this.bikeTitle,
    this.cancelReason,
    this.distKm,
  });

  List<String> get allProblems =>
      problemIds.isEmpty ? [problemId] : problemIds;

  MechOrder copyWith({
    OrderStatus? status,
    DateTime? createdAt,
    MechanicInfo? mechanic,
    String? mechanicId,
    int? priceFinal,
    double? radiusKm,
    double? distKm,
  }) =>
      MechOrder(
        id: id,
        problemId: problemId,
        problemIds: problemIds,
        status: status ?? this.status,
        createdAt: createdAt ?? this.createdAt,
        mechanic: mechanic ?? this.mechanic,
        mechanicId: mechanicId ?? this.mechanicId,
        riderId: riderId,
        priceAzn: priceAzn,
        priceFinal: priceFinal ?? this.priceFinal,
        point: point,
        radiusKm: radiusKm ?? this.radiusKm,
        comment: comment,
        landmark: landmark,
        bikeTitle: bikeTitle,
        cancelReason: cancelReason,
        distKm: distKm ?? this.distKm,
      );
}

/// Name + phone of the other party in an SOS / order (server RPC).
class Contact {
  final String name;
  final String? phone;

  /// Profile id and how they come (SOS responders: rider | mechanic | tow).
  final String? id, kind;
  const Contact(this.name, this.phone, {this.id, this.kind});
}

/// A conversation: sos (sender ↔ helper), order (rider ↔ mechanic),
/// listing (buyer ↔ seller), support (user ↔ admins).
class ChatThread {
  final String id, kind;
  final String? refId, peerId, peerName, lastText, lastSender;
  final DateTime lastAt;
  const ChatThread({
    required this.id,
    required this.kind,
    this.refId,
    this.peerId,
    this.peerName,
    this.lastText,
    this.lastSender,
    required this.lastAt,
  });
}

class ChatMsg {
  final int id;
  final String chatId, text;
  final String? senderId;
  final DateTime at;
  const ChatMsg({required this.id, required this.chatId, required this.text, this.senderId, required this.at});
}

/// Public question / remark under a listing.
/// Spare part sold by a mechanic (table mech_parts). Name, phone and area
/// come from the mechanic's page.
class Part {
  final String id, mechanicId, category, title, condition; // condition: new | used
  final int priceAzn;
  final String? fits, desc, ownerId, mechName, phone, area;
  final List<String> photos;
  final bool inStock, blocked;
  final DateTime createdAt;
  const Part({
    required this.id,
    required this.mechanicId,
    required this.category,
    required this.title,
    required this.priceAzn,
    required this.createdAt,
    this.condition = 'new',
    this.fits,
    this.desc,
    this.ownerId,
    this.mechName,
    this.phone,
    this.area,
    this.photos = const [],
    this.inStock = true,
    this.blocked = false,
  });
}

class ListingComment {
  final String id, text;
  final String? authorId, authorName;
  final DateTime at;
  const ListingComment({required this.id, required this.text, this.authorId, this.authorName, required this.at});
}

/// History entry (SOS or order) for the Activity screen.
class ActivityItem {
  final String id, kind; // sos | order
  final List<String> problems;
  final String status;
  final DateTime at;
  final int? price;
  const ActivityItem(
      {required this.id,
      required this.kind,
      required this.problems,
      required this.status,
      required this.at,
      this.price});
}

class AppUser {
  final String id, name, phone, role, username;
  final bool blocked, isAdmin;
  final DateTime? createdAt;
  const AppUser(
      {required this.id,
      required this.name,
      required this.phone,
      required this.role,
      this.username = '',
      this.blocked = false,
      this.isAdmin = false,
      this.createdAt});
}

class Complaint {
  final String id, refType, refId, text, status;
  final DateTime at;
  const Complaint(
      {required this.id,
      required this.refType,
      required this.refId,
      required this.text,
      required this.status,
      required this.at});
}

/// Paid page of a mechanic / tow operator: a Google Play subscription,
/// mirrored on the server by the `billing` function.
class Subscription {
  final String kind; // mechanic | tow
  /// none · active · grace · canceled · on_hold · paused · expired · pending
  final String status;
  final DateTime? paidUntil;
  final bool autoRenew, trial;
  final String? productId;
  const Subscription({
    required this.kind,
    this.status = 'none',
    this.paidUntil,
    this.autoRenew = false,
    this.trial = false,
    this.productId,
  });

  /// The page is public (Google still covers the period).
  bool get live =>
      (status == 'active' || status == 'grace' || status == 'canceled') &&
      paidUntil != null &&
      paidUntil!.isAfter(DateTime.now());

  /// Renewal failed; Google retries, the user should fix the payment method.
  bool get paymentIssue => status == 'grace' || status == 'on_hold';

  /// Auto-renew is off: the page closes at [paidUntil].
  bool get ending => live && !autoRenew;
}

/// Forum question / topic. [ustaPage] = approved mechanic page of the
/// author (the "usta" badge links to it).
class ForumPost {
  final String id, cat, title, body;
  final String? authorId, authorName, ustaPage, bike, bestReply;
  final List<String> photos;
  final int votes, replies, myVote;

  /// A mechanic has answered.
  final bool ustaReplied;
  final DateTime at;
  const ForumPost({
    required this.id,
    required this.cat,
    required this.title,
    this.body = '',
    this.authorId,
    this.authorName,
    this.ustaPage,
    this.bike,
    this.bestReply,
    this.photos = const [],
    this.votes = 0,
    this.replies = 0,
    this.myVote = 0,
    this.ustaReplied = false,
    required this.at,
  });

  bool get solved => bestReply != null;

  ForumPost copyWith({int? votes, int? myVote, int? replies, String? bestReply, bool? ustaReplied}) => ForumPost(
        id: id,
        cat: cat,
        title: title,
        body: body,
        authorId: authorId,
        authorName: authorName,
        ustaPage: ustaPage,
        bike: bike,
        bestReply: bestReply ?? this.bestReply,
        photos: photos,
        votes: votes ?? this.votes,
        replies: replies ?? this.replies,
        myVote: myVote ?? this.myVote,
        ustaReplied: ustaReplied ?? this.ustaReplied,
        at: at,
      );
}

/// Answer in a forum thread; [parent] = the top-level answer it replies to.
class ForumReply {
  final String id, text;
  final String? parent, authorId, authorName, ustaPage;
  final int votes, myVote;
  final DateTime at;
  const ForumReply({
    required this.id,
    required this.text,
    this.parent,
    this.authorId,
    this.authorName,
    this.ustaPage,
    this.votes = 0,
    this.myVote = 0,
    required this.at,
  });

  ForumReply copyWith({int? votes, int? myVote}) => ForumReply(
        id: id,
        text: text,
        parent: parent,
        authorId: authorId,
        authorName: authorName,
        ustaPage: ustaPage,
        votes: votes ?? this.votes,
        myVote: myVote ?? this.myVote,
        at: at,
      );
}


/// A motorcycle make with its models (catalog table moto_brands / moto_models).
class MotoBrand {
  final String id, name;
  final bool popular;
  final List<String> models;
  const MotoBrand({required this.id, required this.name, this.popular = false, this.models = const []});
}
