import 'engine.dart' show engineEmoji;
import 'l10n_features.dart';
import 'l10n_ui.dart';

/// Upper case for [lang]. Azerbaijani has a dotted capital: i → İ
/// (Dart's toUpperCase() gives "I"); ı → I is already right.
String upperFor(String lang, String s) => (lang == 'az' ? s.replaceAll('i', 'İ') : s).toUpperCase();

// AZ / RU / EN. No codegen — one table, easy to extend with a 4th language:
// add the code to [L10n.langs] and a column to every entry.
class L10n {
  final String lang;
  const L10n(this.lang);

  static const langs = ['az', 'ru', 'en'];
  static const langNames = {'az': 'Azərbaycan', 'ru': 'Русский', 'en': 'English'};

  String t(String key) =>
      featureStrings[key]?[lang] ??
      featureStrings[key]?['en'] ??
      uiStrings[key]?[lang] ??
      uiStrings[key]?['en'] ??
      _v[key]?[lang] ??
      _v[key]?['en'] ??
      key;

  /// SOS type label (long form) and emoji, as in the demo grid.
  String sosType(String id) {
    final k = 'sos_$id';
    return featureStrings.containsKey(k) || uiStrings.containsKey(k) ? t(k) : problemName(id);
  }

  static String sosEmoji(String id) => engineEmoji(id);

  /// Upper case in this language (see [upperFor]).
  String up(String s) => upperFor(lang, s);

  /// Template with {placeholders}.
  String f(String key, Map<String, String> args) {
    var s = t(key);
    args.forEach((k, v) => s = s.replaceAll('{$k}', v));
    return s;
  }

  /// Pluralized count string. RU: one/few/many, EN: one/other, AZ: one form.
  String n(String key, int count) {
    final forms = _plural[key]?[lang] ?? _plural[key]?['en'];
    if (forms == null) return '$count $key';
    String pick;
    if (lang == 'ru') {
      final m10 = count % 10, m100 = count % 100;
      if (m10 == 1 && m100 != 11) {
        pick = forms[0];
      } else if (m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14)) {
        pick = forms[1];
      } else {
        pick = forms[2];
      }
    } else if (lang == 'en') {
      pick = count == 1 ? forms[0] : forms[1];
    } else {
      pick = forms[0];
    }
    return pick.replaceAll('{n}', '$count');
  }

  String ago(DateTime at) {
    final d = DateTime.now().difference(at);
    if (d.inMinutes < 1) return t('justNow');
    if (d.inMinutes < 60) return f('minAgo', {'n': '${d.inMinutes}'});
    if (d.inHours < 24) return f('hAgo', {'n': '${d.inHours}'});
    if (d.inDays < 30) return f('dAgo', {'n': '${d.inDays}'});
    return date(at);
  }

  /// "21 noyabr" — day and month, no time.
  String day(DateTime d) => '${d.day} ${(_months[lang] ?? _months['en']!)[d.month - 1]}';

  String date(DateTime d) {
    final m = (_months[lang] ?? _months['en']!)[d.month - 1];
    final hh = d.hour.toString().padLeft(2, '0');
    final mm = d.minute.toString().padLeft(2, '0');
    return '${d.day} $m, $hh:$mm';
  }

  String eta(double minutes) {
    final m = minutes.ceil().clamp(1, 999);
    return f('etaMin', {'n': '$m'});
  }

  // ───────────────────────── Problems / services ─────────────────────────

  /// What an SOS / a mechanic call / a mechanic page is about: the engine
  /// type only (the old repair categories are gone). 'accident' is set by
  /// crash detection, never picked by hand.
  static const problemIds = ['petrol', 'electric'];
  static const serviceIds = problemIds;

  static const _problems = <String, Map<String, String>>{
    'petrol': {'az': 'Benzinli', 'ru': 'Бензиновый', 'en': 'Petrol'},
    'electric': {'az': 'Elektrikli', 'ru': 'Электрический', 'en': 'Electric'},
    // Rows saved before engine types (history only).
    'chain': {'az': 'Zəncir/ulduz', 'ru': 'Цепь/звёзды', 'en': 'Chain/sprockets'},
    'oil': {'az': 'Yağ dəyişmə', 'ru': 'Замена масла', 'en': 'Oil change'},
    'fuel': {'az': 'Yanacaq bitib', 'ru': 'Кончился бензин', 'en': 'Out of fuel'},
    'cable': {'az': 'Tros', 'ru': 'Трос', 'en': 'Cable'},
    'tire': {'az': 'Təkər', 'ru': 'Колесо', 'en': 'Flat tire'},
    'start': {'az': 'İşə düşmür', 'ru': 'Не заводится', 'en': "Won't start"},
    'battery': {'az': 'Akkumulyator', 'ru': 'Аккумулятор', 'en': 'Battery'},
    'brake': {'az': 'Əyləc', 'ru': 'Тормоза', 'en': 'Brakes'},
    'overheat': {'az': 'Qızma', 'ru': 'Перегрев', 'en': 'Overheating'},
    'engine': {'az': 'Mühərrik', 'ru': 'Двигатель', 'en': 'Engine'},
    'electrical': {'az': 'Elektrik', 'ru': 'Электрика', 'en': 'Electrical'},
    'carb': {'az': 'Karbürator', 'ru': 'Карбюратор', 'en': 'Carburetor'},
    'diagnostics': {'az': 'Diaqnostika', 'ru': 'Диагностика', 'en': 'Diagnostics'},
    'accident': {'az': 'Qəza', 'ru': 'Авария', 'en': 'Accident'},
    'other': {'az': 'Digər', 'ru': 'Другое', 'en': 'Other'},
  };

  String problemName(String id) => _problems[id]?[lang] ?? _problems[id]?['en'] ?? id;

  static const _months = {
    'az': ['yan', 'fev', 'mar', 'apr', 'may', 'iyn', 'iyl', 'avq', 'sen', 'okt', 'noy', 'dek'],
    'ru': ['янв', 'фев', 'мар', 'апр', 'мая', 'июн', 'июл', 'авг', 'сен', 'окт', 'ноя', 'дек'],
    'en': ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'],
  };

  static const _plural = <String, Map<String, List<String>>>{
    'answersN': {
      'az': ['{n} cavab'],
      'ru': ['{n} ответ', '{n} ответа', '{n} ответов'],
      'en': ['{n} answer', '{n} answers'],
    },
    'mastersN': {
      'az': ['{n} usta'],
      'ru': ['{n} мастер', '{n} мастера', '{n} мастеров'],
      'en': ['{n} mechanic', '{n} mechanics'],
    },
    'towsN': {
      'az': ['{n} evakuator'],
      'ru': ['{n} эвакуатор', '{n} эвакуатора', '{n} эвакуаторов'],
      'en': ['{n} tow truck', '{n} tow trucks'],
    },
    'onCallNear': {
      'az': ['Yaxında {n} usta çağırışa hazırdır'],
      'ru': ['{n} механик на выезде рядом', '{n} механика на выезде рядом', '{n} механиков на выезде рядом'],
      'en': ['{n} mechanic on call nearby', '{n} mechanics on call nearby'],
    },
    'pDays': {
      'az': ['{n} gün'],
      'ru': ['{n} день', '{n} дня', '{n} дней'],
      'en': ['{n} day', '{n} days'],
    },
    'pWeeks': {
      'az': ['{n} həftə'],
      'ru': ['{n} неделя', '{n} недели', '{n} недель'],
      'en': ['{n} week', '{n} weeks'],
    },
    'pMonths': {
      'az': ['{n} ay'],
      'ru': ['{n} месяц', '{n} месяца', '{n} месяцев'],
      'en': ['{n} month', '{n} months'],
    },
    'pYears': {
      'az': ['{n} il'],
      'ru': ['{n} год', '{n} года', '{n} лет'],
      'en': ['{n} year', '{n} years'],
    },
    'mechOnlineCount': {
      'az': ['Yaxınlıqda {n} usta onlayn'],
      'ru': ['{n} механик рядом онлайн', '{n} механика рядом онлайн', '{n} механиков рядом онлайн'],
      'en': ['{n} mechanic online nearby', '{n} mechanics online nearby'],
    },
    'sosNearbyCount': {
      'az': ['Yaxınlıqda {n} SOS'],
      'ru': ['{n} SOS рядом', '{n} SOS рядом', '{n} SOS рядом'],
      'en': ['{n} SOS nearby', '{n} SOS nearby'],
    },
    'respondersCount': {
      'az': ['{n} nəfər gəlir'],
      'ru': ['едет {n}', 'едут {n}', 'едут {n}'],
      'en': ['{n} coming', '{n} coming'],
    },
    'respondersComing': {
      'az': ['{n} nəfər köməyə gəlir'],
      'ru': ['{n} человек едет на помощь', '{n} человека едут на помощь', '{n} человек едут на помощь'],
      'en': ['{n} rider is on the way', '{n} riders are on the way'],
    },
    'rideMembers': {
      'az': ['Sürüşdə {n} nəfər'],
      'ru': ['В поездке {n} человек', 'В поездке {n} человека', 'В поездке {n} человек'],
      'en': ['{n} rider in the ride', '{n} riders in the ride'],
    },
    'hoursN': {
      'az': ['{n} saat'],
      'ru': ['{n} час', '{n} часа', '{n} часов'],
      'en': ['{n} hour', '{n} hours'],
    },
    'contactsCount': {
      'az': ['{n} kontakt'],
      'ru': ['{n} контакт', '{n} контакта', '{n} контактов'],
      'en': ['{n} contact', '{n} contacts'],
    },
    'listingsCount': {
      'az': ['{n} elan'],
      'ru': ['{n} объявление', '{n} объявления', '{n} объявлений'],
      'en': ['{n} listing', '{n} listings'],
    },
    'ordersDone': {
      'az': ['{n} sifariş'],
      'ru': ['{n} заказ', '{n} заказа', '{n} заказов'],
      'en': ['{n} job', '{n} jobs'],
    },
    'ordersNearby': {
      'az': ['Yaxınlıqda {n} sifariş'],
      'ru': ['{n} заказ рядом', '{n} заказа рядом', '{n} заказов рядом'],
      'en': ['{n} order nearby', '{n} orders nearby'],
    },
  };

  static const _v = <String, Map<String, String>>{
    // ── Brand / onboarding ──
    'appName': {'az': 'YoldaşMoto', 'ru': 'YoldashMoto', 'en': 'YoldashMoto'},
    'welcomeTitle': {'az': 'Yolda heç kim\ntək qalmır.', 'ru': 'Никто не останется\nодин на дороге.', 'en': 'Nobody gets left\nalone on the road.'},
    'welcomeBody': {
      'az': 'Bir toxunuşla yaxınlıqdakı motosikletçilər, ustalar və evakuatorlar sənin köməyə ehtiyacın olduğunu görür.',
      'ru': 'Одно нажатие — и мотоциклисты, механики и эвакуаторы рядом видят, что вам нужна помощь.',
      'en': 'One tap and nearby riders, mechanics and tow trucks see that you need help.',
    },
    'perkSos': {'az': 'Yaxınlıqdakı sürücülərə SOS', 'ru': 'SOS мотоциклистам поблизости', 'en': 'SOS to riders nearby'},
    'perkCrash': {'az': 'Avtomatik qəza aşkarlanması', 'ru': 'Автоматическое определение аварии', 'en': 'Automatic crash detection'},
    'perkMech': {'az': 'Usta və evakuator çağırışı', 'ru': 'Вызов механика и эвакуатора', 'en': 'Mechanics and tow trucks on call'},
    'createAccount': {'az': 'Hesab yarat', 'ru': 'Создать аккаунт', 'en': 'Create account'},
    'haveAccount': {'az': 'Artıq hesabım var', 'ru': 'У меня уже есть аккаунт', 'en': 'I already have an account'},
    'noAccount': {'az': 'Hesabınız yoxdur? Qeydiyyat', 'ru': 'Нет аккаунта? Регистрация', 'en': 'No account? Sign up'},
    'loginTitle': {'az': 'Xoş gəldin', 'ru': 'С возвращением', 'en': 'Welcome back'},
    'loginBody': {'az': 'Telefon nömrəsi və şifrə ilə daxil ol.', 'ru': 'Войдите по номеру телефона и паролю.', 'en': 'Log in with your phone number and password.'},
    'signupTitle': {'az': 'Qeydiyyat', 'ru': 'Регистрация', 'en': 'Create account'},
    'signupBody': {'az': 'Hər şeyi sonra profildə dəyişə bilərsən.', 'ru': 'Всё можно изменить позже в профиле.', 'en': 'You can change everything later in your profile.'},
    'iAm': {'az': 'Mən', 'ru': 'Я', 'en': 'I am a'},
    'login': {'az': 'Daxil ol', 'ru': 'Войти', 'en': 'Log in'},
    'name': {'az': 'Ad', 'ru': 'Имя', 'en': 'Name'},
    'nameHint': {'az': 'Adınız', 'ru': 'Как вас зовут', 'en': 'Your name'},
    'yourName': {'az': 'Adınız', 'ru': 'Ваше имя', 'en': 'Your name'},
    'phone': {'az': 'Telefon', 'ru': 'Телефон', 'en': 'Phone'},
    'password': {'az': 'Şifrə', 'ru': 'Пароль', 'en': 'Password'},
    'passwordHint': {'az': 'Ən azı 8 simvol', 'ru': 'Минимум 8 символов', 'en': 'At least 8 characters'},
    'agreeTo': {'az': 'Razıyam:', 'ru': 'Я принимаю', 'en': 'I agree to the'},
    'termsLink': {'az': 'şərtlər və məxfilik', 'ru': 'условия и политику конфиденциальности', 'en': 'terms and privacy policy'},
    'ridingType': {'az': 'Sürüş tipi', 'ru': 'Как вы ездите', 'en': 'Riding type'},
    'riding_personal': {'az': 'Şəxsi', 'ru': 'Для себя', 'en': 'Personal'},
    'riding_courier': {'az': 'Kuryer', 'ru': 'Курьер', 'en': 'Courier'},
    'riding_both': {'az': 'Hər ikisi', 'ru': 'Оба', 'en': 'Both'},
    'role_rider': {'az': 'Sürücü', 'ru': 'Мотоциклист', 'en': 'Rider'},
    'role_mechanic': {'az': 'Usta', 'ru': 'Механик', 'en': 'Mechanic'},
    'role_tow': {'az': 'Evakuator', 'ru': 'Эвакуатор', 'en': 'Tow'},
    'role_admin': {'az': 'Admin', 'ru': 'Админ', 'en': 'Admin'},
    'mechKind': {'az': 'Usta tipi', 'ru': 'Тип работы', 'en': 'How you work'},
    'kind_mobile': {'az': 'Səyyar', 'ru': 'Выездной', 'en': 'Mobile'},
    'kind_garage': {'az': 'Qaraj', 'ru': 'Гараж', 'en': 'Garage'},
    'kind_both': {'az': 'Hər ikisi', 'ru': 'Оба', 'en': 'Both'},
    'services': {'az': 'Xidmətlər', 'ru': 'Услуги', 'en': 'Services'},
    'area': {'az': 'Rayon', 'ru': 'Район', 'en': 'Area'},
    'areaHint': {'az': 'Məs. Nəsimi', 'ru': 'Напр. Насими', 'en': 'e.g. Nasimi'},
    'company': {'az': 'Ad / şirkət', 'ru': 'Имя / компания', 'en': 'Name / company'},
    'companyHint': {'az': 'MotoEvak Bakı', 'ru': 'MotoEvak Баку', 'en': 'MotoEvak Baku'},
    'truckType': {'az': 'Maşın tipi', 'ru': 'Тип машины', 'en': 'Truck type'},
    'truck_platform': {'az': 'Platforma', 'ru': 'Платформа', 'en': 'Platform'},
    'truck_van': {'az': 'Furqon', 'ru': 'Фургон', 'en': 'Van'},
    'truck_universal': {'az': 'Universal', 'ru': 'Универсал', 'en': 'Universal'},
    'priceLines': {'az': 'Qiymətlər', 'ru': 'Цены', 'en': 'Prices'},
    'priceLinesHint': {'az': 'Hər sətirdə bir qiymət:\nŞəhər · 25–35 ₼', 'ru': 'По одной на строку:\nГород · 25–35 ₼', 'en': 'One per line:\nCity · 25–35 ₼'},
    'demoMode': {
      'az': 'Demo rejimi: server qoşulmayıb, istənilən nömrə ilə daxil olun.',
      'ru': 'Демо-режим: сервер не подключён, войдите с любым номером.',
      'en': 'Demo mode: no server configured — any number works.',
    },
    'demoBadge': {'az': 'Demo rejimi', 'ru': 'Демо-режим', 'en': 'Demo mode'},

    // ── Errors ──
    'errBadCredentials': {'az': 'Telefon və ya şifrə yanlışdır', 'ru': 'Неверный телефон или пароль', 'en': 'Wrong phone or password'},
    'errPhoneTaken': {'az': 'Bu nömrə artıq qeydiyyatdadır', 'ru': 'Этот номер уже зарегистрирован', 'en': 'This number is already registered'},
    'errWeakPassword': {'az': 'Şifrə ən azı 8 simvol olmalıdır', 'ru': 'Пароль должен быть не короче 8 символов', 'en': 'Password must be at least 8 characters'},
    'errRateLimit': {'az': 'Çox cəhd. Bir az sonra yenidən yoxlayın', 'ru': 'Слишком много попыток. Попробуйте позже', 'en': 'Too many attempts. Try again later'},
    'errNetwork': {'az': 'İnternet yoxdur. Bağlantını yoxlayın', 'ru': 'Нет соединения. Проверьте интернет', 'en': 'No connection. Check your internet'},
    'errForbidden': {'az': 'Bu əməliyyata icazə yoxdur', 'ru': 'Нет доступа к этому действию', 'en': 'You are not allowed to do this'},
    'errGeneric': {'az': 'Nəsə alınmadı. Yenidən cəhd edin', 'ru': 'Что-то пошло не так. Попробуйте ещё раз', 'en': 'Something went wrong. Please try again'},
    'errLoad': {'az': 'Yükləmək alınmadı', 'ru': 'Не удалось загрузить', 'en': "Couldn't load"},
    'errSchema': {'az': 'Verilənlər bazası yenilənməyib (schema.sql)', 'ru': 'База не обновлена (schema.sql)', 'en': 'Database not migrated (schema.sql)'},
    'errFillPhonePass': {'az': 'Telefon və şifrəni daxil edin', 'ru': 'Введите телефон и пароль', 'en': 'Enter phone and password'},
    'errName': {'az': 'Adınızı daxil edin', 'ru': 'Введите имя', 'en': 'Enter your name'},
    'errPhone': {'az': 'Nömrəni yoxlayın: +994 XX XXX XX XX', 'ru': 'Проверьте номер: +994 XX XXX XX XX', 'en': 'Check the number: +994 XX XXX XX XX'},
    'errCompany': {'az': 'Ad və ya şirkəti daxil edin', 'ru': 'Укажите имя или компанию', 'en': 'Enter a name or company'},
    'errTerms': {'az': 'Şərtləri qəbul edin', 'ru': 'Примите условия', 'en': 'Please accept the terms'},
    'errBlocked': {'az': 'Hesab bloklanıb. Dəstəyə yazın', 'ru': 'Аккаунт заблокирован. Напишите в поддержку', 'en': 'Account blocked. Contact support'},
    'errMechForm': {'az': 'Ad və ən azı bir xidmət seçin', 'ru': 'Укажите имя и хотя бы одну услугу', 'en': 'Add a name and at least one service'},
    'errListingForm': {'az': 'Model, qiymət və ili yoxlayın', 'ru': 'Проверьте модель, цену и год', 'en': 'Check model, price and year'},
    'errBikeForm': {'az': 'Marka, model və ili daxil edin', 'ru': 'Укажите марку, модель и год', 'en': 'Enter make, model and year'},

    // ── Navigation ──
    'map': {'az': 'Xəritə', 'ru': 'Карта', 'en': 'Map'},
    'market': {'az': 'Bazar', 'ru': 'Маркет', 'en': 'Market'},
    'profile': {'az': 'Profil', 'ru': 'Профиль', 'en': 'Profile'},
    'work': {'az': 'İş', 'ru': 'Работа', 'en': 'Work'},
    'mechanics': {'az': 'Ustalar', 'ru': 'Механики', 'en': 'Mechanics'},
    'tow': {'az': 'Evakuator', 'ru': 'Эвакуатор', 'en': 'Tow'},
    'toMap': {'az': 'Xəritəyə', 'ru': 'На карту', 'en': 'Back to map'},
    'notFound': {'az': 'Tapılmadı', 'ru': 'Не найдено', 'en': 'Not found'},

    // ── Common ──
    'cancel': {'az': 'Ləğv et', 'ru': 'Отмена', 'en': 'Cancel'},
    'back': {'az': 'Geri', 'ru': 'Назад', 'en': 'Back'},
    'save': {'az': 'Yadda saxla', 'ru': 'Сохранить', 'en': 'Save'},
    'saved': {'az': 'Yadda saxlanıldı', 'ru': 'Сохранено', 'en': 'Saved'},
    'savedOffline': {'az': 'Cihazda saxlanıldı, şəbəkə olanda sinxronlaşacaq', 'ru': 'Сохранено на устройстве, синхронизируется позже', 'en': 'Saved on device, will sync later'},
    'confirm': {'az': 'Təsdiqlə', 'ru': 'Подтвердить', 'en': 'Confirm'},
    'delete': {'az': 'Sil', 'ru': 'Удалить', 'en': 'Delete'},
    'edit': {'az': 'Redaktə et', 'ru': 'Редактировать', 'en': 'Edit'},
    'add': {'az': 'Əlavə et', 'ru': 'Добавить', 'en': 'Add'},
    'send': {'az': 'Göndər', 'ru': 'Отправить', 'en': 'Send'},
    'skip': {'az': 'Keç', 'ru': 'Пропустить', 'en': 'Skip'},
    'open': {'az': 'Aç', 'ru': 'Открыть', 'en': 'Open'},
    'retry': {'az': 'Yenidən cəhd et', 'ru': 'Повторить', 'en': 'Try again'},
    'clear': {'az': 'Təmizlə', 'ru': 'Очистить', 'en': 'Clear'},
    'yes': {'az': 'Bəli', 'ru': 'Да', 'en': 'Yes'},
    'none': {'az': 'Yoxdur', 'ru': 'Нет', 'en': 'None'},
    'all': {'az': 'Hamısı', 'ru': 'Все', 'en': 'All'},
    'call': {'az': 'Zəng et', 'ru': 'Позвонить', 'en': 'Call'},
    'navigate': {'az': 'Marşrut', 'ru': 'Маршрут', 'en': 'Directions'},
    'details': {'az': 'Təfərrüatlar', 'ru': 'Подробнее', 'en': 'Details'},
    'online': {'az': 'Onlayn', 'ru': 'Онлайн', 'en': 'Online'},
    'offline': {'az': 'Oflayn', 'ru': 'Офлайн', 'en': 'Offline'},
    'onlineNow': {'az': 'İndi onlayn', 'ru': 'Сейчас онлайн', 'en': 'Online now'},
    'availableNow': {'az': 'İndi boşdur', 'ru': 'Свободен', 'en': 'Available'},
    'busy': {'az': 'Məşğul', 'ru': 'Занят', 'en': 'Busy'},
    'verified': {'az': 'Təsdiqlənib', 'ru': 'Проверен', 'en': 'Verified'},
    'report': {'az': 'Şikayət et', 'ru': 'Пожаловаться', 'en': 'Report'},
    'reportHint': {'az': 'Nə baş verdi?', 'ru': 'Что случилось?', 'en': 'What happened?'},
    'reportSent': {'az': 'Şikayət göndərildi', 'ru': 'Жалоба отправлена', 'en': 'Report sent'},
    'justNow': {'az': 'indicə', 'ru': 'только что', 'en': 'just now'},
    'minAgo': {'az': '{n} dəq əvvəl', 'ru': '{n} мин назад', 'en': '{n} min ago'},
    'hAgo': {'az': '{n} saat əvvəl', 'ru': '{n} ч назад', 'en': '{n} h ago'},
    'dAgo': {'az': '{n} gün əvvəl', 'ru': '{n} дн назад', 'en': '{n} d ago'},
    'etaMin': {'az': '{n} dəq', 'ru': '{n} мин', 'en': '{n} min'},
    'myLocation': {'az': 'Mənim yerim', 'ru': 'Моё местоположение', 'en': 'My location'},
    'locationOff': {'az': 'Yer məlumatı söndürülüb', 'ru': 'Геолокация выключена', 'en': 'Location is off'},

    // ── Map / home ──
    'needHelp': {'az': 'Kömək lazımdır?', 'ru': 'Нужна помощь?', 'en': 'Need help?'},
    'needHelpBody': {
      'az': 'SOS radiusdakı bütün sürücülərə gedəcək.',
      'ru': 'SOS получат все мотоциклисты в вашем радиусе.',
      'en': 'Every rider within your radius gets the SOS.',
    },
    'callMechanic': {'az': 'Usta çağır', 'ru': 'Вызвать механика', 'en': 'Call a mechanic'},
    'myOrder': {'az': 'Sifarişim', 'ru': 'Мой заказ', 'en': 'My order'},
    'mySosActive': {'az': 'SOS-unuz aktivdir', 'ru': 'Ваш SOS активен', 'en': 'Your SOS is active'},
    'waitingResponders': {'az': 'Yaxınlıqdakı sürücülərə bildiriş getdi', 'ru': 'Мотоциклисты рядом получили сигнал', 'en': 'Nearby riders have been alerted'},
    'sosNearby': {'az': 'Yaxınlıqda SOS', 'ru': 'SOS рядом', 'en': 'SOS nearby'},
    'openSos': {'az': 'SOS-a bax', 'ru': 'Открыть SOS', 'en': 'View SOS'},
    'setupMechTitle': {'az': 'Usta səhifəni yarat', 'ru': 'Создайте страницу механика', 'en': 'Set up your mechanic page'},
    'setupMechBody': {'az': 'Xidmətləri göstərin və sifariş qəbul edin.', 'ru': 'Укажите услуги и начните принимать заказы.', 'en': 'List your services and start taking orders.'},
    'setupMech': {'az': 'Başla', 'ru': 'Начать', 'en': 'Get started'},
    'setupTowTitle': {'az': 'Evakuator səhifəni yarat', 'ru': 'Создайте страницу эвакуатора', 'en': 'Set up your tow page'},
    'setupTowBody': {'az': 'Sürücülər sizə birbaşa zəng edəcək.', 'ru': 'Мотоциклисты будут звонить вам напрямую.', 'en': 'Riders will call you directly.'},
    'setupTow': {'az': 'Başla', 'ru': 'Начать', 'en': 'Get started'},
    'mstatus_approved': {'az': 'Təsdiqlənib', 'ru': 'Одобрен', 'en': 'Approved'},
    'mstatus_rejected': {'az': 'Rədd edilib', 'ru': 'Отклонено', 'en': 'Rejected'},
    'mstatus_suspended': {'az': 'Dayandırılıb', 'ru': 'Приостановлен', 'en': 'Suspended'},
    'mstatusBody_review': {
      'az': 'Admin profilinizi yoxlayır. Təsdiqdən sonra sifarişlər gələcək.',
      'ru': 'Администратор проверяет профиль. После одобрения начнут приходить заказы.',
      'en': 'An admin is reviewing your profile. Orders start after approval.',
    },
    'mstatusBody_rejected': {'az': 'Məlumatları düzəldib yenidən göndərin.', 'ru': 'Исправьте данные и отправьте заново.', 'en': 'Fix your details and resubmit.'},
    'mstatusBody_suspended': {'az': 'Hesab müvəqqəti dayandırılıb. Dəstəyə yazın.', 'ru': 'Аккаунт временно приостановлен. Напишите в поддержку.', 'en': 'Your account is suspended. Contact support.'},
    'mstatusBody_approved': {'az': '', 'ru': '', 'en': ''},
    'editProfile': {'az': 'Profili redaktə et', 'ru': 'Редактировать профиль', 'en': 'Edit profile'},
    'youAreOnline': {'az': 'Onlaynsınız', 'ru': 'Вы онлайн', 'en': "You're online"},
    'youAreOffline': {'az': 'Oflaynsınız', 'ru': 'Вы офлайн', 'en': "You're offline"},
    'goOnlineHint': {'az': 'Sifariş almaq üçün onlayn olun', 'ru': 'Включите, чтобы получать заказы', 'en': 'Go online to receive orders'},
    'onlineHint': {'az': 'Yeriniz sürücülərə görünür', 'ru': 'Ваше местоположение видно клиентам', 'en': 'Riders can see your location'},
    'openInbox': {'az': 'Sifarişlər', 'ru': 'Заказы', 'en': 'Orders'},
    'towAvailHint': {'az': 'Məşğul olanda söndürün', 'ru': 'Выключайте, когда заняты', 'en': 'Turn off when busy'},
    'myTowPage': {'az': 'Evakuator səhifəm', 'ru': 'Моя страница эвакуатора', 'en': 'My tow page'},

    // ── SOS ──
    'sosTitle': {'az': 'SOS', 'ru': 'SOS', 'en': 'SOS'},
    'whatHappened': {'az': 'Nə baş verib?', 'ru': 'Что случилось?', 'en': 'What happened?'},
    'sosRadiusInfo': {'az': '{km} km radiusdakı sürücülər bildiriş alacaq', 'ru': 'Получат мотоциклисты в радиусе {km} км', 'en': 'Riders within {km} km will be alerted'},
    'pickProblem': {'az': 'Problemi seçin', 'ru': 'Выберите проблему', 'en': 'Pick a problem'},
    'accidentHint': {'az': 'Yaralı varsa, əvvəlcə 103-ə zəng edin.', 'ru': 'Если есть пострадавшие — сначала звоните 103.', 'en': 'If anyone is injured, call 103 first.'},
    'callAmbulance': {'az': 'Təcili yardım · 103', 'ru': 'Скорая · 103', 'en': 'Ambulance · 103'},
    'emergency112': {'az': 'Təcili xidmət · 112', 'ru': 'Экстренная служба · 112', 'en': 'Emergency · 112'},
    'canMove': {'az': 'Moto hərəkət edə bilir?', 'ru': 'Мотоцикл на ходу?', 'en': 'Can the bike move?'},
    'noNeedTow': {'az': 'Xeyr, evakuator lazımdır', 'ru': 'Нет, нужен эвакуатор', 'en': 'No, needs towing'},
    'whereAreYou': {'az': 'Haradasınız', 'ru': 'Где вы', 'en': 'Your location'},
    'dragMapHint': {'az': 'Dəqiq yeri göstərmək üçün xəritəni sürüşdürün', 'ru': 'Сдвиньте карту, чтобы уточнить точку', 'en': 'Drag the map to adjust the pin'},
    'noGpsHint': {'az': 'GPS yoxdur — pin-i əl ilə qoyun', 'ru': 'Нет GPS — поставьте точку вручную', 'en': 'No GPS — place the pin manually'},
    'landmarkHint': {'az': 'Oriyentir (məs. Neftçilər m. yanında)', 'ru': 'Ориентир (напр. у м. Нефтчиляр)', 'en': 'Landmark (e.g. near Neftchilar metro)'},
    'commentHint': {'az': 'Şərh (istəyə görə)', 'ru': 'Комментарий (необязательно)', 'en': 'Comment (optional)'},
    'addPhoto': {'az': 'Foto əlavə et', 'ru': 'Добавить фото', 'en': 'Add photo'},
    'sendSos': {'az': 'SOS göndər', 'ru': 'Отправить SOS', 'en': 'Send SOS'},
    'sosSent': {'az': 'SOS göndərildi', 'ru': 'SOS отправлен', 'en': 'SOS sent'},
    'sosQueued': {'az': 'İnternet yoxdur — bağlantı olan kimi göndəriləcək', 'ru': 'Нет сети — отправим, как только появится связь', 'en': 'Offline — will send as soon as you reconnect'},
    'sosSyncedOffline': {'az': 'Oflayn yaradılan SOS göndərildi', 'ru': 'SOS, созданный без сети, отправлен', 'en': 'SOS created offline has been sent'},
    'sosActive': {'az': 'SOS aktivdir', 'ru': 'SOS активен', 'en': 'SOS active'},
    'onTheirWay': {'az': 'Yoldadırlar', 'ru': 'В пути', 'en': 'On their way'},
    'moreHelp': {'az': 'Əlavə kömək', 'ru': 'Ещё помощь', 'en': 'More help'},
    'findTow': {'az': 'Evakuator tap', 'ru': 'Найти эвакуатор', 'en': 'Find a tow truck'},
    'shareLocation': {'az': 'Yerimi paylaş', 'ru': 'Поделиться местоположением', 'en': 'Share my location'},
    'shareSosText': {'az': 'YoldaşMoto: köməyə ehtiyacım var. Yerim:', 'ru': 'YoldashMoto: мне нужна помощь. Я здесь:', 'en': 'YoldashMoto: I need help. My location:'},
    'problemSolved': {'az': 'Problem həll olundu', 'ru': 'Проблема решена', 'en': 'Problem solved'},
    'falseAlarm': {'az': 'Yalan həyəcan', 'ru': 'Ложная тревога', 'en': 'False alarm'},
    'closeSosBody': {'az': 'SOS bağlanacaq, köməyə gələnlərə bildiriş gedəcək.', 'ru': 'SOS закроется, откликнувшиеся получат уведомление.', 'en': 'The SOS closes and responders are notified.'},
    'falseAlarmBody': {'az': 'Köməyə gələnlər dərhal xəbərdar ediləcək.', 'ru': 'Откликнувшиеся сразу получат уведомление.', 'en': 'Responders will be notified right away.'},
    'noActiveSos': {'az': 'Aktiv SOS yoxdur', 'ru': 'Нет активного SOS', 'en': 'No active SOS'},
    'sosClosed': {'az': 'SOS bağlanıb', 'ru': 'SOS закрыт', 'en': 'SOS closed'},
    'sosClosedBody': {'az': 'Görünür, problem artıq həll olunub.', 'ru': 'Похоже, проблема уже решена.', 'en': 'Looks like the problem is solved.'},
    'sosClosedSolved': {'az': 'SOS bağlandı: problem həll olundu. Təşəkkürlər!', 'ru': 'SOS закрыт: проблема решена. Спасибо!', 'en': 'SOS closed: problem solved. Thank you!'},
    'sosClosedFalse': {'az': 'SOS ləğv edildi: yalan həyəcan', 'ru': 'SOS отменён: ложная тревога', 'en': 'SOS cancelled: false alarm'},
    'helpComing': {'az': 'Kömək gəlir', 'ru': 'Помощь едет', 'en': 'Help is coming'},
    'helpComingBody': {'az': 'Bir sürücü sizə tərəf gəlir', 'ru': 'Мотоциклист едет к вам', 'en': 'A rider is heading to you'},
    'imComing': {'az': 'Gəlirəm', 'ru': 'Я еду', 'en': "I'm coming"},
    'youAreComing': {'az': 'Siz yoldasınız · marşrut', 'ru': 'Вы в пути · маршрут', 'en': "You're on the way · directions"},
    'bikeMoves': {'az': 'Moto hərəkət edir', 'ru': 'Мотоцикл на ходу', 'en': 'Bike can move'},
    'bikeNoMove': {'az': 'Moto hərəkət etmir — evakuator lazımdır', 'ru': 'Мотоцикл не на ходу — нужен эвакуатор', 'en': "Bike can't move — needs towing"},
    'sender': {'az': 'Göndərən', 'ru': 'Отправитель', 'en': 'Sender'},
    'reportSos': {'az': 'SOS-dan şikayət', 'ru': 'Пожаловаться на SOS', 'en': 'Report SOS'},
    'crashTitle': {'az': 'Qəza aşkarlandı', 'ru': 'Похоже на аварию', 'en': 'Crash detected'},
    'crashBody': {
      'az': 'Hər şey qaydasındadırsa, düyməni basın. Əks halda yaxınlıqdakılara SOS göndəriləcək.',
      'ru': 'Если всё в порядке — нажмите кнопку. Иначе мы отправим SOS тем, кто рядом.',
      'en': "If you're fine, tap the button. Otherwise we'll send an SOS to people nearby.",
    },
    'imOk': {'az': 'Yaxşıyam', 'ru': 'Я в порядке', 'en': "I'm OK"},
    'sendNow': {'az': 'İndi göndər', 'ru': 'Отправить сейчас', 'en': 'Send now'},
    'crashSent': {'az': 'Qəza SOS-u göndərildi', 'ru': 'SOS об аварии отправлен', 'en': 'Crash SOS sent'},
    'crashSentBody': {'az': 'Yaxınlıqdakı sürücülər xəbərdar edildi', 'ru': 'Мотоциклисты рядом оповещены', 'en': 'Nearby riders have been alerted'},
    'crashSms': {'az': 'YoldaşMoto: qəza aşkarlandı. Yer:', 'ru': 'YoldashMoto: обнаружена авария. Место:', 'en': 'YoldashMoto: crash detected. Location:'},
    'crashNotSent': {'az': 'SOS göndərilmədi', 'ru': 'SOS не отправлен', 'en': 'SOS was not sent'},
    'crashNotSentBody': {
      'az': 'Siqnalı göndərmək alınmadı. Kömək lazımdırsa, 112-yə zəng edin.',
      'ru': 'Не удалось отправить сигнал. Если нужна помощь — звоните 112.',
      'en': "The alert couldn't be sent. If you need help, call 112.",
    },
    'crashAlertBody': {
      'az': 'Tətbiqi açın və "Yaxşıyam" düyməsinə basın, yoxsa SOS göndəriləcək.',
      'ru': 'Откройте приложение и нажмите «Я в порядке», иначе будет отправлен SOS.',
      'en': 'Open the app and tap "I\'m OK", or an SOS will be sent.',
    },
    'call112': {'az': '112-yə zəng', 'ru': 'Позвонить 112', 'en': 'Call 112'},
    'crashAutoComment': {'az': 'Avtomatik qəza aşkarlanması', 'ru': 'Автоопределение аварии', 'en': 'Automatic crash detection'},

    // ── Call a mechanic ──
    'whatsWrong': {'az': 'Nə xarab olub?', 'ru': 'Что сломалось?', 'en': "What's wrong?"},
    'bike': {'az': 'Motosiklet', 'ru': 'Мотоцикл', 'en': 'Bike'},
    'priceFrom15': {'az': 'Çağırış ~15 ₼-dan', 'ru': 'Выезд от ~15 ₼', 'en': 'Call-out from ~15 ₼'},
    'priceNote': {'az': 'Yekun qiymət yerində razılaşdırılır, nağd ödəniş', 'ru': 'Итоговая цена — на месте, оплата наличными', 'en': 'Final price agreed on the spot, cash'},
    'findMechanic': {'az': 'Usta tap', 'ru': 'Найти механика', 'en': 'Find a mechanic'},
    'searchingMech': {'az': 'Usta axtarılır', 'ru': 'Ищем механика', 'en': 'Finding a mechanic'},
    'searchingBody': {'az': 'Sorğunu yaxınlıqdakı onlayn ustalara göndərdik', 'ru': 'Запрос отправлен онлайн-механикам рядом', 'en': 'Your request went to online mechanics nearby'},
    'widenedTo': {'az': 'Radiusu {km} km-ə genişləndirdik', 'ru': 'Расширили радиус до {km} км', 'en': 'Widened the search to {km} km'},
    'noMechBody': {
      'az': 'Hələ heç kim qəbul etmədi. Qaraj ustalarına zəng edin və ya sürücülərdən kömək istəyin.',
      'ru': 'Пока никто не принял. Позвоните в гараж или попросите помощи у мотоциклистов.',
      'en': 'No one accepted yet. Call a garage or ask nearby riders.',
    },
    'alternatives': {'az': 'Alternativlər', 'ru': 'Другие варианты', 'en': 'Alternatives'},
    'garageMechanics': {'az': 'Qaraj ustaları', 'ru': 'Механики в гаражах', 'en': 'Garage mechanics'},
    'garageMechanicsSub': {'az': 'Birbaşa zəng edin', 'ru': 'Позвоните напрямую', 'en': 'Call them directly'},
    'askRiders': {'az': 'Sürücülərdən kömək', 'ru': 'Помощь мотоциклистов', 'en': 'Ask riders'},
    'askRidersSub': {'az': 'Pulsuz SOS', 'ru': 'Бесплатный SOS', 'en': 'Free SOS'},
    'cancelOrder': {'az': 'Sifarişi ləğv et', 'ru': 'Отменить заказ', 'en': 'Cancel order'},
    'cancelFreeBody': {'az': 'Usta qəbul etməzdən əvvəl ləğv pulsuzdur.', 'ru': 'До принятия механиком отмена бесплатна.', 'en': 'Cancelling is free before a mechanic accepts.'},
    'cancelReason': {'az': 'Ləğv səbəbi', 'ru': 'Причина отмены', 'en': 'Reason for cancelling'},
    'cancelReasonHint': {'az': 'Məs. problem özü həll olundu', 'ru': 'Напр. справился сам', 'en': 'e.g. fixed it myself'},
    'noActiveOrder': {'az': 'Aktiv sifariş yoxdur', 'ru': 'Нет активного заказа', 'en': 'No active order'},
    'arrivesIn': {'az': 'Çatacaq:', 'ru': 'Приедет через', 'en': 'Arrives in'},
    'finalPriceCash': {'az': 'Yekun qiymət · nağd', 'ru': 'Итоговая цена · наличные', 'en': 'Final price · cash'},
    'needTowInstead': {'az': 'Yerində düzəlmir? Evakuator', 'ru': 'Не чинится на месте? Эвакуатор', 'en': "Can't fix on the spot? Tow"},
    'reportProblem': {'az': 'Problem bildir', 'ru': 'Сообщить о проблеме', 'en': 'Report a problem'},
    'confirmPay': {'az': 'Təsdiqlə · {price} ₼ nağd', 'ru': 'Подтвердить · {price} ₼ наличными', 'en': 'Confirm · {price} ₼ cash'},
    'rateTitle': {'az': '{name} necə idi?', 'ru': 'Как вам {name}?', 'en': 'How was {name}?'},
    'reviewHint': {'az': 'Rəy (istəyə görə)', 'ru': 'Отзыв (необязательно)', 'en': 'Review (optional)'},
    'thanksRating': {'az': 'Təşəkkürlər!', 'ru': 'Спасибо!', 'en': 'Thank you!'},
    'tagFast': {'az': 'Sürətli', 'ru': 'Быстро', 'en': 'Fast'},
    'tagFair': {'az': 'Ədalətli qiymət', 'ru': 'Честная цена', 'en': 'Fair price'},
    'tagPolite': {'az': 'Nəzakətli', 'ru': 'Вежливо', 'en': 'Polite'},
    'tagQuality': {'az': 'Keyfiyyətli', 'ru': 'Качественно', 'en': 'Quality work'},
    'st_created': {'az': 'Yaradıldı', 'ru': 'Создан', 'en': 'Created'},
    'st_searching': {'az': 'Usta axtarılır', 'ru': 'Ищем механика', 'en': 'Finding a mechanic'},
    'st_noMechanic': {'az': 'Usta tapılmadı', 'ru': 'Механик не найден', 'en': 'No mechanic found'},
    'st_accepted': {'az': 'Usta qəbul etdi', 'ru': 'Механик принял заказ', 'en': 'Mechanic accepted'},
    'st_onTheWay': {'az': 'Usta yoldadır', 'ru': 'Механик в пути', 'en': 'Mechanic on the way'},
    'st_arrived': {'az': 'Usta çatdı', 'ru': 'Механик на месте', 'en': 'Mechanic arrived'},
    'st_inProgress': {'az': 'Təmir gedir', 'ru': 'Идёт ремонт', 'en': 'Repair in progress'},
    'st_completed': {'az': 'Hazırdır — təsdiqləyin', 'ru': 'Готово — подтвердите', 'en': 'Done — please confirm'},
    'st_closed': {'az': 'Bağlandı', 'ru': 'Закрыт', 'en': 'Closed'},
    'st_cancelled': {'az': 'Ləğv edildi', 'ru': 'Отменён', 'en': 'Cancelled'},
    'st_dispute': {'az': 'Mübahisə', 'ru': 'Спор', 'en': 'Dispute'},
    'sosst_active': {'az': 'Aktiv', 'ru': 'Активен', 'en': 'Active'},
    'sosst_responded': {'az': 'Cavab var', 'ru': 'Есть отклик', 'en': 'Responded'},
    'sosst_resolved': {'az': 'Həll olundu', 'ru': 'Решён', 'en': 'Resolved'},
    'sosst_expired': {'az': 'Bağlandı', 'ru': 'Закрыт', 'en': 'Closed'},
    'sosst_escalated': {'az': 'Ustaya ötürüldü', 'ru': 'Передан механику', 'en': 'Escalated'},

    // ── Mechanic workspace ──
    'maxRadius': {'az': 'Maksimal radius', 'ru': 'Максимальный радиус', 'en': 'Max radius'},
    'currentJob': {'az': 'Cari sifariş', 'ru': 'Текущий заказ', 'en': 'Current job'},
    'incoming': {'az': 'Gələn sifarişlər', 'ru': 'Входящие заказы', 'en': 'Incoming'},
    'offlineInbox': {'az': 'Sifariş görmək üçün onlayn olun', 'ru': 'Включите онлайн, чтобы видеть заказы', 'en': 'Go online to see orders'},
    'noOrdersYet': {'az': 'Hələ sifariş yoxdur', 'ru': 'Пока заказов нет', 'en': 'No orders yet'},
    'noOrdersYetSub': {'az': 'Yeni sifariş gələndə səsli bildiriş alacaqsınız', 'ru': 'Мы громко уведомим о новом заказе', 'en': "We'll alert you loudly when one comes in"},
    'accept': {'az': 'Qəbul et', 'ru': 'Принять', 'en': 'Accept'},
    'alreadyTaken': {'az': 'Artıq başqa usta götürüb', 'ru': 'Заказ уже взял другой механик', 'en': 'Another mechanic already took it'},
    'newOrder': {'az': 'Yeni sifariş', 'ru': 'Новый заказ', 'en': 'New order'},
    'orderCancelled': {'az': 'Sifariş ləğv edildi', 'ru': 'Заказ отменён', 'en': 'Order cancelled'},
    'orderClosed': {'az': 'Sifariş bağlandı', 'ru': 'Заказ закрыт', 'en': 'Order closed'},
    'thanksWork': {'az': 'Müştəri təsdiqlədi. Əla iş!', 'ru': 'Клиент подтвердил. Отличная работа!', 'en': 'Rider confirmed. Great job!'},
    'noActiveJob': {'az': 'Aktiv sifariş yoxdur', 'ru': 'Нет активного заказа', 'en': 'No active job'},
    'actOnTheWay': {'az': 'Yola çıxdım', 'ru': 'Выехал', 'en': "I'm on my way"},
    'actArrived': {'az': 'Çatdım', 'ru': 'Я на месте', 'en': "I've arrived"},
    'actStart': {'az': 'İşə başla', 'ru': 'Начать работу', 'en': 'Start work'},
    'actFinish': {'az': 'Bitir', 'ru': 'Завершить', 'en': 'Finish'},
    'finalPrice': {'az': 'Yekun qiymət, ₼', 'ru': 'Итоговая цена, ₼', 'en': 'Final price, ₼'},
    'finish': {'az': 'Bitir', 'ru': 'Завершить', 'en': 'Finish'},
    'waitingRiderConfirm': {'az': 'Müştərinin təsdiqi gözlənilir', 'ru': 'Ждём подтверждения клиента', 'en': 'Waiting for the rider to confirm'},
    'rider': {'az': 'Müştəri', 'ru': 'Клиент', 'en': 'Rider'},
    'cashOnly': {'az': 'Nağd ödəniş', 'ru': 'Оплата наличными', 'en': 'Cash payment'},
    'recommendTow': {'az': 'Evakuator tövsiyə et', 'ru': 'Порекомендовать эвакуатор', 'en': 'Recommend a tow'},
    'mechPage': {'az': 'Usta səhifəsi', 'ru': 'Страница механика', 'en': 'Mechanic page'},
    'becomeMechanic': {'az': 'Usta ol', 'ru': 'Стать механиком', 'en': 'Become a mechanic'},
    'becomeTow': {'az': 'Evakuator ol', 'ru': 'Стать эвакуатором', 'en': 'Become a tow operator'},
    'publicName': {'az': 'Görünən ad', 'ru': 'Публичное имя', 'en': 'Public name'},
    'publicNameHint': {'az': 'Kamran Usta', 'ru': 'Камран Уста', 'en': 'Kamran Usta'},
    'addCustom': {'az': 'Öz xidmətin', 'ru': 'Своя услуга', 'en': 'Custom'},
    'customService': {'az': 'Xidmət əlavə et', 'ru': 'Добавить услугу', 'en': 'Add a service'},
    'customServiceHint': {'az': 'Məs. Yağ dəyişmə', 'ru': 'Напр. Замена масла', 'en': 'e.g. Oil change'},
    'workingHours': {'az': 'İş saatları', 'ru': 'Часы работы', 'en': 'Working hours'},
    'garageLocation': {'az': 'Qarajın yeri', 'ru': 'Где гараж', 'en': 'Garage location'},
    'note': {'az': 'Qeyd', 'ru': 'Примечание', 'en': 'Note'},
    'noteHint': {'az': 'Məs. evə də gəlirəm', 'ru': 'Напр. выезжаю на дом', 'en': 'e.g. I also come to you'},
    'uploadId': {'az': 'Şəxsiyyət vəsiqəsi', 'ru': 'Удостоверение личности', 'en': 'ID document'},
    'docsPrivate': {'az': 'Sənədləri yalnız admin görür.', 'ru': 'Документы видит только администратор.', 'en': 'Only admins can see documents.'},

    // ── Directory ──
    'noMechanics': {'az': 'Yaxınlıqda usta yoxdur', 'ru': 'Рядом нет механиков', 'en': 'No mechanics nearby'},
    'noMechanicsSub': {'az': 'Filtrləri dəyişin və ya SOS göndərin', 'ru': 'Измените фильтры или отправьте SOS', 'en': 'Change filters or send an SOS'},
    'noTows': {'az': 'Evakuator tapılmadı', 'ru': 'Эвакуаторы не найдены', 'en': 'No tow trucks found'},
    'towPaidDirect': {'az': 'Evakuatora ödəniş birbaşa, tətbiqdən kənar edilir.', 'ru': 'Эвакуатор оплачивается напрямую, вне приложения.', 'en': 'Tow trucks are paid directly, outside the app.'},
    'iAmMechanic': {'az': 'Mən ustayam →', 'ru': 'Я механик →', 'en': "I'm a mechanic →"},
    'iAmTow': {'az': 'Evakuatorum var →', 'ru': 'У меня эвакуатор →', 'en': 'I run a tow truck →'},
    'reviews': {'az': 'Rəylər', 'ru': 'Отзывы', 'en': 'Reviews'},
    'prices': {'az': 'Qiymətlər', 'ru': 'Цены', 'en': 'Prices'},

    // ── Market ──
    'searchBikes': {'az': 'Marka, model, şəhər', 'ru': 'Марка, модель, город', 'en': 'Make, model, city'},
    'favorites': {'az': 'Seçilmişlər', 'ru': 'Избранное', 'en': 'Saved'},
    'lt_moto': {'az': 'Motosiklet', 'ru': 'Мотоцикл', 'en': 'Motorcycle'},
    'lt_moped': {'az': 'Moped', 'ru': 'Мопед', 'en': 'Moped'},
    'lt_scooter': {'az': 'Skuter', 'ru': 'Скутер', 'en': 'Scooter'},
    'sort_new': {'az': 'Yenilər', 'ru': 'Сначала новые', 'en': 'Newest'},
    'sort_cheap': {'az': 'Ucuzlar', 'ru': 'Сначала дешёвые', 'en': 'Cheapest'},
    'sort_exp': {'az': 'Bahalılar', 'ru': 'Сначала дорогие', 'en': 'Most expensive'},
    'noListings': {'az': 'Elan tapılmadı', 'ru': 'Объявлений не найдено', 'en': 'No listings found'},
    'noFavs': {'az': 'Seçilmiş elan yoxdur', 'ru': 'В избранном пусто', 'en': 'Nothing saved yet'},
    'sellBike': {'az': 'Moto sat', 'ru': 'Продать мото', 'en': 'Sell a bike'},
    'inspected': {'az': 'Yoxlanılıb', 'ru': 'Проверен', 'en': 'Inspected'},
    'listingGone': {'az': 'Elan silinib', 'ru': 'Объявление удалено', 'en': 'Listing removed'},
    'deleteListing': {'az': 'Elanı silmək?', 'ru': 'Удалить объявление?', 'en': 'Delete listing?'},
    'deleteListingBody': {'az': 'Bu əməliyyat geri qaytarılmır.', 'ru': 'Это действие нельзя отменить.', 'en': "This can't be undone."},
    'reportListing': {'az': 'Elandan şikayət', 'ru': 'Пожаловаться на объявление', 'en': 'Report listing'},
    'specs': {'az': 'Xüsusiyyətlər', 'ru': 'Характеристики', 'en': 'Specs'},
    'type': {'az': 'Növ', 'ru': 'Тип', 'en': 'Type'},
    'year': {'az': 'İl', 'ru': 'Год', 'en': 'Year'},
    'mileage': {'az': 'Yürüş', 'ru': 'Пробег', 'en': 'Mileage'},
    'engine': {'az': 'Mühərrik', 'ru': 'Объём', 'en': 'Engine'},
    'color': {'az': 'Rəng', 'ru': 'Цвет', 'en': 'Color'},
    'city': {'az': 'Şəhər', 'ru': 'Город', 'en': 'City'},
    'price': {'az': 'Qiymət', 'ru': 'Цена', 'en': 'Price'},
    'description': {'az': 'Təsvir', 'ru': 'Описание', 'en': 'Description'},
    'descriptionHint': {'az': 'Vəziyyət, servis tarixçəsi, nə dəyişdirilib', 'ru': 'Состояние, обслуживание, что менялось', 'en': 'Condition, service history, what was replaced'},
    'inspection': {'az': 'Usta yoxlaması', 'ru': 'Проверка механиком', 'en': 'Mechanic inspection'},
    'inspectionSub': {'az': 'Almadan əvvəl motonu yoxlatdırın', 'ru': 'Проверьте мотоцикл перед покупкой', 'en': 'Have the bike checked before buying'},
    'inspStep1': {'az': 'Kataloqdan usta seçin və satıcı ilə görüş təyin edin.', 'ru': 'Выберите механика в каталоге и договоритесь о встрече с продавцом.', 'en': 'Pick a mechanic and arrange a meeting with the seller.'},
    'inspStep2': {'az': 'Usta mühərriki, zənciri, əyləcləri, elektriki və sənədləri yoxlayır.', 'ru': 'Механик проверит двигатель, цепь, тормоза, электрику и документы.', 'en': 'The mechanic checks engine, chain, brakes, electrics and papers.'},
    'inspStep3': {'az': 'Nəticədən sonra elanda “Yoxlanılıb” nişanı görünür.', 'ru': 'После проверки на объявлении появится значок «Проверен».', 'en': 'Afterwards the listing gets an “Inspected” badge.'},
    'chooseMechanic': {'az': 'Usta seç', 'ru': 'Выбрать механика', 'en': 'Choose a mechanic'},
    'inspectionRequested': {'az': 'Sorğu qeydə alındı', 'ru': 'Запрос зарегистрирован', 'en': 'Request recorded'},
    'callSeller': {'az': 'Zəng et', 'ru': 'Позвонить', 'en': 'Call'},
    'noPhone': {'az': 'Telefon göstərilməyib', 'ru': 'Телефон не указан', 'en': 'No phone listed'},
    'myListings': {'az': 'Elanlarım', 'ru': 'Мои объявления', 'en': 'My listings'},
    'noMyListings': {'az': 'Hələ elanınız yoxdur', 'ru': 'У вас пока нет объявлений', 'en': 'No listings yet'},
    'newListing': {'az': 'Yeni elan', 'ru': 'Новое объявление', 'en': 'New listing'},
    'photos': {'az': 'Foto', 'ru': 'Фото', 'en': 'Photos'},
    'makeModel': {'az': 'Marka və model', 'ru': 'Марка и модель', 'en': 'Make and model'},
    'publish': {'az': 'Dərc et', 'ru': 'Опубликовать', 'en': 'Publish'},
    'listingPublished': {'az': 'Elan dərc olundu', 'ru': 'Объявление опубликовано', 'en': 'Listing published'},

    // ── Profile ──
    'mine': {'az': 'Mənim', 'ru': 'Моё', 'en': 'Mine'},
    'garage': {'az': 'Qarajım', 'ru': 'Мой гараж', 'en': 'My garage'},
    'activity': {'az': 'Tarixçə', 'ru': 'История', 'en': 'Activity'},
    'notifs': {'az': 'Bildirişlər', 'ru': 'Уведомления', 'en': 'Notifications'},
    'noNotifs': {'az': 'Bildiriş yoxdur', 'ru': 'Уведомлений нет', 'en': 'No notifications'},
    'safety': {'az': 'Təhlükəsizlik', 'ru': 'Безопасность', 'en': 'Safety'},
    'emergencyContacts': {'az': 'Təcili kontaktlar', 'ru': 'Экстренные контакты', 'en': 'Emergency contacts'},
    'crashDetection': {'az': 'Qəza aşkarlanması', 'ru': 'Определение аварии', 'en': 'Crash detection'},
    'crashDetectionSub': {'az': 'Sürüş zamanı güclü zərbədə SOS', 'ru': 'SOS при сильном ударе во время езды', 'en': 'SOS on a hard impact while riding'},
    'sosRadius': {'az': 'SOS radiusu', 'ru': 'Радиус SOS', 'en': 'SOS radius'},
    'showOnMap': {'az': 'Xəritədə görün', 'ru': 'Показывать меня на карте', 'en': 'Show me on the map'},
    'showOnMapSub': {'az': 'Təxmini yer, adsız', 'ru': 'Примерно и без имени', 'en': 'Approximate, without your name'},
    'app': {'az': 'Tətbiq', 'ru': 'Приложение', 'en': 'App'},
    'language': {'az': 'Dil', 'ru': 'Язык', 'en': 'Language'},
    'theme': {'az': 'Mövzu', 'ru': 'Тема', 'en': 'Theme'},
    'theme_dark': {'az': 'Qaranlıq', 'ru': 'Тёмная', 'en': 'Dark'},
    'theme_light': {'az': 'İşıqlı', 'ru': 'Светлая', 'en': 'Light'},
    'theme_system': {'az': 'Sistem', 'ru': 'Как в системе', 'en': 'System'},
    'terms': {'az': 'Şərtlər və məxfilik', 'ru': 'Условия и конфиденциальность', 'en': 'Terms & privacy'},
    'admin': {'az': 'Admin', 'ru': 'Админ', 'en': 'Admin'},
    'adminPanel': {'az': 'Admin paneli', 'ru': 'Админ-панель', 'en': 'Admin panel'},
    'switchRole': {'az': 'Rolu dəyiş', 'ru': 'Сменить роль', 'en': 'Switch role'},
    'logout': {'az': 'Çıxış', 'ru': 'Выйти', 'en': 'Log out'},
    'logoutQ': {'az': 'Hesabdan çıxmaq?', 'ru': 'Выйти из аккаунта?', 'en': 'Log out?'},
    'deleteAccount': {'az': 'Hesabı sil', 'ru': 'Удалить аккаунт', 'en': 'Delete account'},
    'deleteAccountQ': {'az': 'Hesab silinsin?', 'ru': 'Удалить аккаунт?', 'en': 'Delete your account?'},
    'deleteSubQ': {'az': 'Abunəlik aktivdir', 'ru': 'Подписка активна', 'en': 'Your subscription is active'},
    'deleteSubBody': {
      'az': 'Hesabı silmək Google Play abunəliyini dayandırmır — ödəniş davam edəcək. Əvvəlcə Google Play-də ləğv edin.',
      'ru': 'Удаление аккаунта не отменяет подписку в Google Play — списания продолжатся. Сначала отмените её в Google Play.',
      'en': 'Deleting the account does not cancel the Google Play subscription — you would still be charged. Cancel it in Google Play first.',
    },
    'deleteSubManage': {'az': 'Google Play-i aç', 'ru': 'Открыть Google Play', 'en': 'Open Google Play'},
    'deleteSubContinue': {'az': 'Yenə də sil', 'ru': 'Всё равно удалить', 'en': 'Delete anyway'},
    'deleteAppleQ': {'az': 'Apple təsdiqi alınmadı', 'ru': 'Apple не подтвердил', 'en': 'Apple did not confirm'},
    'deleteAppleBody': {
      'az': 'Hesabı yenə də silə bilərsiniz. Onda Apple icazəsini iPhone ayarlarında, Apple ID bölməsində özünüz ləğv edin.',
      'ru': 'Аккаунт всё равно можно удалить. Тогда отзовите доступ Apple сами: настройки iPhone, раздел Apple ID.',
      'en': 'You can still delete the account. Then remove the Apple access yourself in iPhone Settings, under your Apple ID.',
    },
    'deleteAccountBody': {
      'az': 'Profil, motolar, elanlar və tarixçə həmişəlik silinəcək.',
      'ru': 'Профиль, мотоциклы, объявления и история будут удалены навсегда.',
      'en': 'Your profile, bikes, listings and history will be deleted permanently.',
    },
    'accountDeleted': {'az': 'Hesab silindi', 'ru': 'Аккаунт удалён', 'en': 'Account deleted'},
    'deletionRequested': {'az': 'Silinmə sorğusu göndərildi', 'ru': 'Запрос на удаление отправлен', 'en': 'Deletion request sent'},
    'phoneLocked': {'az': 'Nömrə hesaba bağlıdır və dəyişdirilmir', 'ru': 'Номер привязан к аккаунту и не меняется', 'en': 'Your number is your login and cannot be changed'},
    'contactsInfo': {
      'az': 'SOS göndərəndə və ya qəza aşkarlananda bu adamlara tətbiqdə təcili bildiriş gedəcək, yeriniz də göstəriləcək. Bunun üçün onlar YoldashMoto-da bu nömrə ilə qeydiyyatdan keçməlidir.',
      'ru': 'Когда вы отправите SOS или произойдёт авария, эти люди получат срочное уведомление в приложении с вашим местом. Для этого они должны зарегистрироваться в YoldashMoto с этим номером.',
      'en': "When you send an SOS or a crash is detected, these people get an urgent alert in the app with your location. They need a YoldashMoto account with this number.",
    },
    'addContact': {'az': 'Kontakt əlavə et', 'ru': 'Добавить контакт', 'en': 'Add contact'},
    'contactsMax': {'az': '3 kontakta qədər', 'ru': 'До 3 контактов', 'en': 'Up to 3 contacts'},
    'noBikes': {'az': 'Qaraj boşdur', 'ru': 'Гараж пуст', 'en': 'Your garage is empty'},
    'noBikesSub': {'az': 'Moto SOS və sifarişlərə avtomatik əlavə olunur', 'ru': 'Мотоцикл подставится в SOS и заказы автоматически', 'en': 'Your bike is attached to SOS and orders automatically'},
    'addBike': {'az': 'Moto əlavə et', 'ru': 'Добавить мотоцикл', 'en': 'Add a bike'},
    'editBike': {'az': 'Moto', 'ru': 'Мотоцикл', 'en': 'Bike'},
    'deleteBikeQ': {'az': 'Motonu silmək?', 'ru': 'Удалить мотоцикл?', 'en': 'Delete this bike?'},
    'default': {'az': 'Əsas', 'ru': 'Основной', 'en': 'Default'},
    'defaultBikeHint': {'az': 'Seçilmiş moto sifarişlərə avtomatik əlavə olunur.', 'ru': 'Отмеченный мотоцикл подставляется в заказы.', 'en': 'The selected bike is attached to orders.'},
    'make': {'az': 'Marka', 'ru': 'Марка', 'en': 'Make'},
    'model': {'az': 'Model', 'ru': 'Модель', 'en': 'Model'},
    'plate': {'az': 'Nömrə nişanı', 'ru': 'Госномер', 'en': 'Plate'},
    'noActivity': {'az': 'Tarixçə boşdur', 'ru': 'История пуста', 'en': 'No activity yet'},
    'noActivitySub': {'az': 'SOS və sifarişlər burada görünəcək', 'ru': 'Здесь появятся ваши SOS и заказы', 'en': 'Your SOS and orders will appear here'},

    // ── Admin ──
    'adm_dash': {'az': 'İcmal', 'ru': 'Обзор', 'en': 'Overview'},
    'adm_users': {'az': 'İstifadəçilər', 'ru': 'Пользователи', 'en': 'Users'},
    'adm_listings': {'az': 'Elanlar', 'ru': 'Объявления', 'en': 'Listings'},
    'adm_complaints': {'az': 'Şikayətlər', 'ru': 'Жалобы', 'en': 'Complaints'},
    'adm_settings': {'az': 'Ayarlar', 'ru': 'Настройки', 'en': 'Settings'},
    'stat_users': {'az': 'İstifadəçi', 'ru': 'Пользователей', 'en': 'Users'},
    'stat_sos24': {'az': 'SOS · 24 saat', 'ru': 'SOS · 24 ч', 'en': 'SOS · 24 h'},
    'stat_orders24': {'az': 'Sifariş · 24 saat', 'ru': 'Заказов · 24 ч', 'en': 'Orders · 24 h'},
    'stat_online': {'az': 'Onlayn usta', 'ru': 'Механиков онлайн', 'en': 'Mechanics online'},
    'stat_complaints': {'az': 'Açıq şikayət', 'ru': 'Открытых жалоб', 'en': 'Open complaints'},
    'approve': {'az': 'Təsdiqlə', 'ru': 'Одобрить', 'en': 'Approve'},
    'reject': {'az': 'Rədd et', 'ru': 'Отклонить', 'en': 'Reject'},
    'rejectReason': {'az': 'Rədd səbəbi', 'ru': 'Причина отказа', 'en': 'Reason'},
    'rejectReasonHint': {'az': 'İstifadəçi bunu görəcək', 'ru': 'Пользователь увидит это', 'en': 'The user will see this'},
    'searchUsers': {'az': 'Ad və ya telefon', 'ru': 'Имя или телефон', 'en': 'Name or phone'},
    'nothingFound': {'az': 'Heç nə tapılmadı', 'ru': 'Ничего не найдено', 'en': 'Nothing found'},
    'block': {'az': 'Blokla', 'ru': 'Заблокировать', 'en': 'Block'},
    'unblock': {'az': 'Blokdan çıxar', 'ru': 'Разблокировать', 'en': 'Unblock'},
    'blocked': {'az': 'Bloklanıb', 'ru': 'Заблокирован', 'en': 'Blocked'},
    'markInspected': {'az': '“Yoxlanılıb” qoy', 'ru': 'Отметить «Проверен»', 'en': 'Mark inspected'},
    'unmarkInspected': {'az': '“Yoxlanılıb”-ı sil', 'ru': 'Снять «Проверен»', 'en': 'Unmark inspected'},
    'markVip': {'az': '7 günlük VIP ver', 'ru': 'Дать VIP на 7 дней', 'en': 'Give 7 days of VIP'},
    'unmarkVip': {'az': 'VIP-i sil', 'ru': 'Убрать VIP', 'en': 'Remove VIP'},
    'removeListing': {'az': 'Elanı gizlət', 'ru': 'Снять с публикации', 'en': 'Remove listing'},
    'restoreListing': {'az': 'Yenidən dərc et', 'ru': 'Вернуть в публикацию', 'en': 'Publish again'},
    'deleteForever': {'az': 'Həmişəlik sil', 'ru': 'Удалить навсегда', 'en': 'Delete for good'},
    'deleteListingQ': {'az': 'Elan silinsin?', 'ru': 'Удалить объявление?', 'en': 'Delete this listing?'},
    'listingRemoved': {'az': 'Gizlədilib', 'ru': 'Снято', 'en': 'Removed'},
    'noComplaints': {'az': 'Açıq şikayət yoxdur', 'ru': 'Открытых жалоб нет', 'en': 'No open complaints'},
    'resolve': {'az': 'Bağla', 'ru': 'Закрыть', 'en': 'Resolve'},
    'matching': {'az': 'Uyğunlaşdırma', 'ru': 'Подбор механика', 'en': 'Matching'},
    'setG': {'az': 'Zərbə həddi, g', 'ru': 'Порог удара, g', 'en': 'Impact threshold, g'},
    'setSpeed': {'az': 'Minimal sürət, km/s', 'ru': 'Мин. скорость, км/ч', 'en': 'Min speed, km/h'},
    'setCountdown': {'az': 'Geri sayım, san', 'ru': 'Обратный отсчёт, сек', 'en': 'Countdown, sec'},
    'setTimeout': {'az': 'Axtarış vaxtı, san', 'ru': 'Время поиска, сек', 'en': 'Search timeout, sec'},

    // ── Legal ──
    'tosTitle': {'az': 'İstifadə şərtləri', 'ru': 'Условия использования', 'en': 'Terms of service'},
    'tosBody': {
      'az': 'SOS icma köməyidir və heç bir zəmanət vermir. Həyati təhlükə olduqda həmişə 112/103-ə zəng edin. Yalan SOS hesabın bloklanmasına səbəb olur. Usta, evakuator və satıcılar müstəqil şəxslərdir; xidmətin keyfiyyətinə görə onlar məsuliyyət daşıyır.',
      'ru': 'SOS — это помощь сообщества без каких-либо гарантий. При угрозе жизни всегда звоните 112/103. За ложные SOS аккаунт блокируется. Механики, эвакуаторы и продавцы — независимые лица и сами отвечают за качество услуг.',
      'en': 'SOS is community help with no guarantees. If life is at risk, always call 112/103. False SOS alerts lead to a ban. Mechanics, tow operators and sellers are independent and responsible for their services.',
    },
    'privacyTitle': {'az': 'Məxfilik', 'ru': 'Конфиденциальность', 'en': 'Privacy'},
    'privacyBody': {
      'az': 'Xəritədə yeriniz təxmini və adsız göstərilir. Dəqiq yer yalnız aktiv SOS zamanı yaxınlıqdakı sürücülərə və qəbul edilmiş sifariş zamanı ustaya, yalnız müddət ərzində görünür. Hesabı silməklə bütün məlumatlarınız silinir.',
      'ru': 'На карте ваше местоположение показывается примерно и без имени. Точная точка видна только во время активного SOS — мотоциклистам рядом, и во время принятого заказа — механику, и только на это время. При удалении аккаунта удаляются все данные.',
      'en': 'On the map your location is approximate and anonymous. Your exact location is shared only during an active SOS (with nearby riders) or an accepted order (with that mechanic), and only for its duration. Deleting your account deletes all your data.',
    },
    'paymentsTitle': {'az': 'Ödənişlər', 'ru': 'Оплата', 'en': 'Payments'},
    'paymentsBody': {
      'az': 'Rəqəmsal funksiyalar (usta / evakuator səhifəsinə abunəlik, VIP elan, qaldırma, TOP) yalnız Google Play vasitəsilə ödənilir; abunəliyi Google Play-də ləğv etmək olar. Ustanın işi nağd ödənilir, evakuator və qaraj ustaları ilə birbaşa hesablaşırsınız. Usta qəbul etməzdən əvvəl ləğv pulsuzdur.',
      'ru': 'Цифровые функции (подписка страницы механика / эвакуатора, VIP-объявления, поднятие, ТОП) оплачиваются только через Google Play; подписку можно отменить в Google Play. Работа механика оплачивается наличными, с эвакуаторами и гаражами вы рассчитываетесь напрямую. Отмена до принятия заказа бесплатна.',
      'en': 'Digital features (mechanic / tow page subscriptions, VIP listings, boosts, TOP) are paid only through Google Play; cancel subscriptions in Google Play. Mechanic work is paid in cash; tow trucks and garages are paid directly. Cancelling before a mechanic accepts is free.'
    },
    'privacyFull': {'az': 'Tam məxfilik siyasəti', 'ru': 'Полная политика конфиденциальности', 'en': 'Full privacy policy'},
  };
}
