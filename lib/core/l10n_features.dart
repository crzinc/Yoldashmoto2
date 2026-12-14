// Strings of: engine types (instead of repair categories), "don't want to
// ride to a workshop? call a mechanic", the 30-day listing boost and the
// forum. Looked up before l10n_ui.dart, so a key here also overrides an
// older text with the same key.
const featureStrings = <String, Map<String, String>>{
  // ── Engine types ──
  'engT_petrol': {'az': 'Benzinli', 'ru': 'Бензиновый', 'en': 'Petrol'},
  'engT_electric': {'az': 'Elektrikli', 'ru': 'Электро', 'en': 'Electric'},
  'engSub_petrol': {'az': 'Benzin mühərriki: moto, moped, skuter', 'ru': 'ДВС: мото, мопед, скутер', 'en': 'Combustion: bike, moped, scooter'},
  'engSub_electric': {'az': 'Akkumulyator, motor-təkər, kontroller', 'ru': 'Аккумулятор, мотор-колесо, контроллер', 'en': 'Battery, hub motor, controller'},
  'engMechSub_petrol': {'az': 'Benzinli motosikletləri təmir edirəm', 'ru': 'Чиню бензиновые мотоциклы', 'en': 'I fix petrol bikes'},
  'engMechSub_electric': {'az': 'Elektrikli moto və skuterləri təmir edirəm', 'ru': 'Чиню электромото и электроскутеры', 'en': 'I fix electric bikes and scooters'},
  'enginesServed': {'az': 'Hansı motosikletlərlə işləyirsiniz', 'ru': 'С какими мотоциклами работаете', 'en': 'Which bikes you work on'},
  'needOneEngine': {'az': 'Benzinli və ya elektrikli seçin', 'ru': 'Выберите: бензиновые или электро', 'en': 'Choose petrol or electric'},
  'pickEngine': {'az': 'Motosikletin növünü seçin', 'ru': 'Выберите тип мотоцикла', 'en': 'Choose the bike type'},
  'whichBike': {'az': 'Motosikletiniz hansıdır?', 'ru': 'Какой у вас мотоцикл?', 'en': 'What do you ride?'},
  'injuredQ': {'az': 'Yaralı var? Dərhal zəng edin', 'ru': 'Есть пострадавшие? Звоните сразу', 'en': 'Anyone hurt? Call right away'},
  'sos_petrol': {'az': 'Benzinli moto', 'ru': 'Бензиновый мото', 'en': 'Petrol bike'},
  'sos_electric': {'az': 'Elektrikli moto', 'ru': 'Электромото', 'en': 'Electric bike'},

  // ── How a mechanic works ──
  'kind_garage': {'az': 'Emalatxana', 'ru': 'Мастерская', 'en': 'Workshop'},
  'kind_mobile': {'az': 'Çağırışla', 'ru': 'Выезд', 'en': 'On call'},
  'kind_both': {'az': 'Emalatxana + çağırış', 'ru': 'Мастерская + выезд', 'en': 'Workshop + on call'},
  'kindHint_garage': {
    'az': 'Müştərilər sizə gəlir. Xəritədə və siyahıda görünürsünüz, çağırış almırsınız.',
    'ru': 'Клиенты приезжают к вам. Вы на карте и в списке мастерских, вызовы на выезд не приходят.',
    'en': 'Riders come to you. You are on the map and in the list, no call-outs.'
  },
  'kindHint_mobile': {
    'az': 'Siz sürücünün yanına gedirsiniz. Onlayn olanda çağırışlar gəlir.',
    'ru': 'Вы едете к райдеру. Когда вы онлайн, приходят вызовы рядом.',
    'en': 'You ride to the rider. Calls nearby arrive while you are online.'
  },
  'kindHint_both': {
    'az': 'Emalatxananız xəritədədir, onlayn olanda çağırışlar da gəlir.',
    'ru': 'Мастерская на карте, а когда вы онлайн — ещё и вызовы на выезд.',
    'en': 'Your workshop is on the map, and calls arrive while you are online.'
  },
  'kindTag_garage': {'az': '🏠 Emalatxana', 'ru': '🏠 Мастерская', 'en': '🏠 Workshop'},
  'kindTag_mobile': {'az': '🚐 Çağırışla gəlir', 'ru': '🚐 Выезд к вам', 'en': '🚐 Comes to you'},
  'kindTag_both': {'az': '🏠 Emalatxana · 🚐 çağırış', 'ru': '🏠 Мастерская · 🚐 выезд', 'en': '🏠 Workshop · 🚐 on call'},

  // ── Masters tab ──
  'tab_masters': {'az': 'Ustalar', 'ru': 'Мастера', 'en': 'Repair'},
  'mastersTitle': {'az': 'Emalatxanalar', 'ru': 'Мастерские', 'en': 'Workshops'},
  'mastersSub': {
    'az': 'Yaxındakı emalatxanaya gedin və ya ustanı yanınıza çağırın.',
    'ru': 'Приезжайте в мастерскую рядом или вызовите механика к себе.',
    'en': 'Ride to a workshop nearby or call a mechanic to you.'
  },
  'workshopsN': {'az': 'Emalatxanalar · {n}', 'ru': 'Мастерские · {n}', 'en': 'Workshops · {n}'},
  'mobileMechsN': {'az': 'Çağırışla gələn ustalar · {n}', 'ru': 'Выездные механики · {n}', 'en': 'Mechanics on call · {n}'},
  'noMasterSvc': {'az': 'Bu növ üçün usta hələ yoxdur.', 'ru': 'Для этого типа мастеров пока нет.', 'en': 'No mechanics for this type yet.'},
  'joinCta': {
    'az': 'Motosiklet təmir edirsiniz? Qoşulun: emalatxana və ya çağırışla.',
    'ru': 'Чините мотоциклы? Подключайтесь: мастерская или выезд.',
    'en': 'Fix bikes? Join as a workshop or on call.'
  },
  'callHeroKicker': {'az': 'Emalatxanaya getmək istəmirsiniz?', 'ru': 'Не хочешь ехать в мастерскую?', 'en': "Don't want to ride to a workshop?"},
  'callHeroTitle': {'az': 'Ustanı çağır — özü gələcək', 'ru': 'Вызови механика — он приедет сам', 'en': 'Call a mechanic — they come to you'},
  'callHeroNobody': {
    'az': 'Hazırda yaxında boş usta yoxdur — çağırış göndərin, axtarışı genişləndirərik',
    'ru': 'Сейчас рядом свободных нет — отправьте вызов, мы расширим поиск',
    'en': 'Nobody free nearby right now — send a call, we will widen the search'
  },
  'callHeroLive': {'az': 'Çağırışınız: {status}', 'ru': 'Ваш вызов: {status}', 'en': 'Your call: {status}'},
  'callHeroBtn': {'az': 'Usta çağır', 'ru': 'Вызвать механика', 'en': 'Call a mechanic'},
  'callHeroOpen': {'az': 'Çağırışa bax', 'ru': 'Открыть вызов', 'en': 'Open my call'},
  'onCallNow': {'az': '🟢 Çağırışa hazır', 'ru': '🟢 Принимает вызовы', 'en': '🟢 Taking calls'},
  'routeBtn': {'az': 'Marşrut', 'ru': 'Маршрут', 'en': 'Route'},
  'garageNoCall': {
    'az': 'Bu emalatxana çağırışla gəlmir — marşrutla gedin və ya zəng edin.',
    'ru': 'Эта мастерская не выезжает — постройте маршрут или позвоните.',
    'en': 'This workshop does not come out — ride over or call them.'
  },

  // ── Call a mechanic ──
  'callTitle': {'az': 'Usta sizin yanınıza gələcək', 'ru': 'Механик приедет к вам', 'en': 'A mechanic comes to you'},
  'callSub': {
    'az': 'Emalatxanaya getmək lazım deyil: harada olduğunuzu göstərin, yaxındakı səyyar usta çağırışı qəbul edəcək.',
    'ru': 'Ехать в мастерскую не нужно: укажите, где вы, — ближайший выездной механик примет вызов.',
    'en': 'No need to ride to a workshop: show where you are and the nearest mechanic on call takes it.'
  },
  'callCommentHint': {'az': 'Nə baş verib? Məs. işə düşmür, zəncir düşüb', 'ru': 'Что случилось? Напр. не заводится, слетела цепь', 'en': "What happened? e.g. won't start, chain came off"},
  'callNowBtn': {'az': 'Usta çağır', 'ru': 'Вызвать механика', 'en': 'Call a mechanic'},
  'nearestKm': {'az': 'ən yaxını {km}', 'ru': 'ближайший в {km}', 'en': 'nearest {km}'},
  'nobodyOnCall': {'az': 'Hazırda yaxında onlayn usta yoxdur', 'ru': 'Сейчас рядом нет механиков онлайн', 'en': 'No mechanics online nearby right now'},
  'nobodyOnCallSub': {
    'az': 'Çağırışı göndərin: onlayn olan kimi görəcəklər, bir dəqiqədən sonra radiusu 20 km-ə genişləndiririk.',
    'ru': 'Отправьте вызов: его увидят, как только выйдут онлайн, а через минуту мы расширим радиус до 20 км.',
    'en': 'Send it anyway: they see it as soon as they go online, and in a minute we widen to 20 km.'
  },
  'orRideTo': {'az': 'Və ya emalatxanaya: {name} · {km}', 'ru': 'Или в мастерскую: {name} · {km}', 'en': 'Or ride to: {name} · {km}'},
  'waitOrRide': {'az': 'Gözləmək istəmirsiniz? Emalatxanalar', 'ru': 'Не хотите ждать? Мастерские рядом', 'en': "Don't want to wait? Workshops nearby"},
  'rideToWorkshop': {'az': 'Emalatxanaya gedin', 'ru': 'Поехать в мастерскую', 'en': 'Ride to a workshop'},
  'searchingBody': {'az': 'Sorğunu yaxındakı səyyar ustalara göndərdik', 'ru': 'Вызов отправлен выездным механикам рядом', 'en': 'Your call went to mechanics on call nearby'},
  'noMechBody': {
    'az': 'Hələ heç kim qəbul etmədi. Yaxındakı emalatxanaya gedin, evakuator çağırın və ya sürücülərdən kömək istəyin.',
    'ru': 'Пока никто не принял. Можно поехать в мастерскую рядом, вызвать эвакуатор или попросить помощи у райдеров.',
    'en': 'No one accepted yet. Ride to a workshop nearby, call a tow truck or ask riders for help.'
  },

  // ── Mechanic workspace ──
  'garageModeTitle': {'az': 'Siz emalatxanasınız', 'ru': 'Вы — мастерская', 'en': 'You are a workshop'},
  'garageModeBody': {
    'az': 'Sürücülər sizi xəritədə görür və özləri gəlir. Çağırışla getmək istəsəniz, "Çağırışları qəbul et" düyməsini basın.',
    'ru': 'Райдеры видят вас на карте и приезжают сами. Хотите ещё и выезжать на вызовы — включите выезд.',
    'en': 'Riders see you on the map and ride over. Want to take call-outs too? Turn them on.'
  },
  'enableCalls': {'az': 'Çağırışları da qəbul et', 'ru': 'Принимать и вызовы на выезд', 'en': 'Take call-outs too'},
  'callsEnabled': {'az': 'Hazırdır! İndi onlayn olun.', 'ru': 'Готово! Теперь выйдите онлайн.', 'en': 'Done! Now go online.'},
  'garageBannerSub': {'az': 'Sürücülər sizi xəritədə görür', 'ru': 'Райдеры видят вас на карте', 'en': 'Riders see you on the map'},

  // ── Boost (30 days) ──
  'boostTitle': {'az': 'Bust · 30 gün', 'ru': 'Буст · 30 дней', 'en': 'Boost · 30 days'},
  'boostExtendTitle': {'az': 'Bustu 30 gün uzat', 'ru': 'Продлить буст на 30 дней', 'en': 'Extend boost by 30 days'},
  'boostPer': {'az': '/ {n} gün', 'ru': '/ {n} дней', 'en': '/ {n} days'},
  'boostPoint1': {
    'az': 'Bir ay boyunca bütün adi elanlardan yuxarıda',
    'ru': 'Целый месяц выше всех обычных объявлений',
    'en': 'A whole month above all regular listings'
  },
  'boostPoint2': {'az': 'Mavi çərçivə və ⚡ BOOST nişanı', 'ru': 'Синяя рамка и значок ⚡ BOOST', 'en': 'Blue frame and a ⚡ BOOST badge'},
  'boostPoint3': {'az': 'Təkrar alsanız, daha 30 gün əlavə olunur', 'ru': 'Купите ещё раз — добавится ещё 30 дней', 'en': 'Buy again to add another 30 days'},
  'boostCta': {'az': '{price} — qaldır', 'ru': 'Поднять за {price}', 'en': 'Boost for {price}'},
  'boostCtaExtend': {'az': '{price} — uzat', 'ru': 'Продлить за {price}', 'en': 'Extend for {price}'},
  'boostActiveUntil': {'az': 'Bust {date} tarixinədək', 'ru': 'Буст до {date}', 'en': 'Boosted until {date}'},
  'boostDone': {'az': 'Elan 30 günlük qaldırıldı!', 'ru': 'Объявление поднято на 30 дней!', 'en': 'Your listing is boosted for 30 days!'},
  'promoteHintSub': {
    'az': 'Bust elanı bir ay siyahının yuxarısında saxlayır, VIP isə ən əvvəldə.',
    'ru': 'Буст держит объявление наверху целый месяц, VIP — в самом начале.',
    'en': 'A boost keeps the listing near the top for a month, VIP at the very top.'
  },
  'promoteFine': {
    'az': 'Birdəfəlik ödəniş Google Play ilə, avtomatik yenilənmə yoxdur. Müddətlər üst-üstə toplanır.',
    'ru': 'Разовая оплата через Google Play, без автопродления. Сроки суммируются.',
    'en': 'One-time payment via Google Play, no auto-renewal. Periods add up.'
  },
  'payTestMode': {
    'az': 'Test rejimi: hamı üçün pulsuzdur, ödəniş yalnız adminlərə görünür.',
    'ru': 'Тестовый режим: для всех бесплатно, оплата видна только админам.',
    'en': 'Test mode: free for everyone, payments are visible to admins only.'
  },

  // ── Forum ──
  'tab_forum': {'az': 'Forum', 'ru': 'Форум', 'en': 'Forum'},
  'forumTitle': {'az': 'Forum', 'ru': 'Форум', 'en': 'Forum'},
  'forumSub': {'az': 'Problemini yaz: ustalar və motorçular cavab versin.', 'ru': 'Опиши проблему — ответят мастера и мотоциклисты.', 'en': 'Describe your problem — mechanics and riders answer.'},
  'forumNew': {'az': '+ Yazı', 'ru': '+ Пост', 'en': '+ Post'},
  'forumSearch': {'az': 'Axtar: karbürator, zəncir, Quba...', 'ru': 'Поиск: карбюратор, цепь, Губа...', 'en': 'Search: carburetor, chain, Quba...'},
  'fsort_new': {'az': '🕒 Yeni', 'ru': '🕒 Новые', 'en': '🕒 New'},
  'fsort_top': {'az': '🔥 Populyar', 'ru': '🔥 Популярные', 'en': '🔥 Top'},
  'fcat_repair': {'az': 'Təmir', 'ru': 'Ремонт', 'en': 'Repair'},
  'fcat_parts': {'az': 'Ehtiyat hissə', 'ru': 'Запчасти', 'en': 'Parts'},
  'fcat_route': {'az': 'Marşrut', 'ru': 'Маршруты', 'en': 'Routes'},
  'fcat_question': {'az': 'Sual', 'ru': 'Вопрос', 'en': 'Question'},
  'fcat_other': {'az': 'Digər', 'ru': 'Другое', 'en': 'Other'},
  'forumSolved': {'az': '✅ Həll olundu', 'ru': '✅ Решено', 'en': '✅ Solved'},
  'ustaAnswered': {'az': '🔧 usta cavab verib', 'ru': '🔧 ответил мастер', 'en': '🔧 a mechanic answered'},
  'ustaBadge': {'az': '🔧 Usta', 'ru': '🔧 Мастер', 'en': '🔧 Mechanic'},
  'forumEmpty': {'az': 'Hələ yazı yoxdur', 'ru': 'Пока нет постов', 'en': 'No posts yet'},
  'forumEmptySub': {'az': 'İlk sualı siz verin — ustalar cavab verəcək.', 'ru': 'Задайте первый вопрос — мастера ответят.', 'en': 'Ask the first question — mechanics will answer.'},
  'answersTitle': {'az': 'Cavablar ({n})', 'ru': 'Ответы ({n})', 'en': 'Answers ({n})'},
  'noAnswersYet': {'az': 'Hələ cavab yoxdur. İlk siz yazın.', 'ru': 'Ответов пока нет. Напишите первым.', 'en': 'No answers yet. Be the first.'},
  'replyHint': {'az': 'Cavabınızı yazın...', 'ru': 'Ваш ответ...', 'en': 'Your answer...'},
  'replyHintUsta': {'az': 'Usta kimi cavab yazın...', 'ru': 'Ответьте как мастер...', 'en': 'Answer as a mechanic...'},
  'replyingTo': {'az': '{name} adlı istifadəçiyə cavab', 'ru': 'Ответ пользователю {name}', 'en': 'Replying to {name}'},
  'cancelReply': {'az': 'ləğv et', 'ru': 'отмена', 'en': 'cancel'},
  'replyBtn': {'az': 'Cavab yaz', 'ru': 'Ответить', 'en': 'Reply'},
  'markBest': {'az': '✅ Ən yaxşı', 'ru': '✅ Лучший', 'en': '✅ Best'},
  'bestAnswer': {'az': '✅ Ən yaxşı cavab', 'ru': '✅ Лучший ответ', 'en': '✅ Best answer'},
  'bestMarked': {'az': 'Cavab ən yaxşı kimi işarələndi', 'ru': 'Ответ отмечен как лучший', 'en': 'Marked as the best answer'},
  'replySent': {'az': 'Cavabınız paylaşıldı', 'ru': 'Ответ опубликован', 'en': 'Your answer is posted'},
  'replyEmpty': {'az': 'Cavab boşdur', 'ru': 'Ответ пустой', 'en': 'The answer is empty'},
  'deleteReplyQ': {'az': 'Cavab silinsin?', 'ru': 'Удалить ответ?', 'en': 'Delete this answer?'},
  'deletePostQ': {'az': 'Yazı silinsin?', 'ru': 'Удалить пост?', 'en': 'Delete this post?'},
  'deletePostBody': {'az': 'Bütün cavablar da silinəcək.', 'ru': 'Все ответы тоже удалятся.', 'en': 'All answers will be deleted too.'},
  'postDeleted': {'az': 'Yazı silindi', 'ru': 'Пост удалён', 'en': 'Post deleted'},
  'postGone': {'az': 'Yazı silinib və ya tapılmadı', 'ru': 'Пост удалён или не найден', 'en': 'The post was deleted or not found'},
  'reportForum': {'az': 'Şikayət et', 'ru': 'Пожаловаться', 'en': 'Report'},
  'newPost': {'az': 'Yeni yazı', 'ru': 'Новый пост', 'en': 'New post'},
  'editPost': {'az': 'Yazını düzəlt', 'ru': 'Редактировать пост', 'en': 'Edit post'},
  'categoryLbl': {'az': 'Kateqoriya', 'ru': 'Раздел', 'en': 'Section'},
  'postTitleLbl': {'az': 'Başlıq', 'ru': 'Заголовок', 'en': 'Title'},
  'postTitleHint': {'az': 'məs. Moped soyuqda işə düşmür', 'ru': 'напр. Мопед не заводится на холоде', 'en': "e.g. Moped won't start in the cold"},
  'postBodyLbl': {'az': 'Ətraflı', 'ru': 'Подробно', 'en': 'Details'},
  'postBodyHint': {'az': 'Problemi yazın: nə vaxt başladı, nə yoxlamısınız...', 'ru': 'Опишите: когда началось, что уже проверили...', 'en': 'Describe it: when it started, what you checked...'},
  'postBikeLbl': {'az': 'Motosiklet (istəyə görə)', 'ru': 'Мотоцикл (необязательно)', 'en': 'Bike (optional)'},
  'postPhotosLbl': {'az': 'Şəkillər (1–3)', 'ru': 'Фото (1–3)', 'en': 'Photos (1–3)'},
  'publish': {'az': 'Paylaş', 'ru': 'Опубликовать', 'en': 'Publish'},
  'pickCategory': {'az': 'Kateqoriya seçin', 'ru': 'Выберите раздел', 'en': 'Choose a section'},
  'titleTooShort': {'az': 'Başlıq ən azı 5 hərf olsun', 'ru': 'Заголовок — минимум 5 символов', 'en': 'The title needs at least 5 characters'},
  'postSent': {'az': 'Yazınız paylaşıldı', 'ru': 'Пост опубликован', 'en': 'Your post is live'},
  'postUpdated': {'az': 'Yazı yeniləndi', 'ru': 'Пост обновлён', 'en': 'Post updated'},
  'myPostsN': {'az': 'Forumda yazılarım ({n})', 'ru': 'Мои посты на форуме ({n})', 'en': 'My forum posts ({n})'},
  'noMyPosts': {'az': 'Hələ yazınız yoxdur. Forumda sual verə bilərsiniz.', 'ru': 'Постов пока нет. Задайте вопрос на форуме.', 'en': 'No posts yet. Ask the forum a question.'},

  // ── Blocking users (App Store guideline 1.2) ──
  'block': {'az': 'Blokla', 'ru': 'Заблокировать', 'en': 'Block'},
  'blockQ': {'az': '{name} bloklansın?', 'ru': 'Заблокировать {name}?', 'en': 'Block {name}?'},
  'blockUserQ': {'az': 'Bu istifadəçi bloklansın?', 'ru': 'Заблокировать этого пользователя?', 'en': 'Block this user?'},
  'blockSeller': {'az': 'Satıcını blokla', 'ru': 'Заблокировать продавца', 'en': 'Block seller'},
  'blockBody': {
    'az': 'Onun yazılarını, şərhlərini, elanlarını və mesajlarını görməyəcəksiniz, bir-birinizə yaza bilməyəcəksiniz. Blokdan çıxarmaq olar: Profil → Bloklananlar.',
    'ru': 'Вы перестанете видеть его посты, комментарии, объявления и сообщения, а писать друг другу будет нельзя. Разблокировать можно в Профиль → Заблокированные.',
    'en': "You won't see their posts, comments, listings or messages, and you can't message each other. Unblock any time in Profile → Blocked users."
  },
  'contentTitle': {'az': 'Məzmun qaydaları', 'ru': 'Правила контента', 'en': 'Content rules'},
  'contentBody': {
    'az': 'Təhqir, təhdid, nifrət, spam, saxta elan və qanunsuz məzmuna yol verilmir. Belə məzmunu "Şikayət et" ilə bildirin, istifadəçini "Blokla" ilə gizlədin. Şikayətlərə 24 saat ərzində baxılır: məzmun silinir, müəllif bloklanır.',
    'ru': 'Оскорбления, угрозы, разжигание ненависти, спам, фейковые объявления и незаконный контент недопустимы. Сообщайте о таком контенте кнопкой «Пожаловаться», скрывайте пользователя кнопкой «Заблокировать». Жалобы рассматриваются в течение 24 часов: контент удаляется, автор блокируется.',
    'en': 'Abuse, threats, hate speech, spam, fake listings and illegal content are not tolerated. Report such content with "Report" and hide a user with "Block". Reports are reviewed within 24 hours: the content is removed and its author is banned.'
  },
  'blockedDone': {'az': 'İstifadəçi bloklandı', 'ru': 'Пользователь заблокирован', 'en': 'User blocked'},
  'unblock': {'az': 'Blokdan çıxar', 'ru': 'Разблокировать', 'en': 'Unblock'},
  'unblockedDone': {'az': 'Blokdan çıxarıldı', 'ru': 'Пользователь разблокирован', 'en': 'User unblocked'},
  'blockedUsers': {'az': 'Bloklananlar', 'ru': 'Заблокированные', 'en': 'Blocked users'},
  'noBlocked': {'az': 'Heç kimi bloklamamısınız', 'ru': 'Вы никого не блокировали', 'en': "You haven't blocked anyone"},
  'chatBlockedByMe': {'az': 'Bu istifadəçini blokladınız', 'ru': 'Вы заблокировали этого пользователя', 'en': 'You blocked this user'},
  'errChatClosed': {'az': 'Bu söhbətə yazmaq mümkün deyil', 'ru': 'В этот чат нельзя написать', 'en': "Messages can't be sent in this chat"},

  // ── SOS: what happened (quick tags, written into the note) ──
  'whatHappenedQ': {'az': 'Nə baş verib?', 'ru': 'Что случилось?', 'en': 'What happened?'},
  'sosTag_flat': {'az': '🛞 Təkər partlayıb', 'ru': '🛞 Пробито колесо', 'en': '🛞 Flat tire'},
  'sosTag_fuel': {'az': '⛽ Yanacaq bitib', 'ru': '⛽ Кончилось топливо', 'en': '⛽ Out of fuel'},
  'sosTag_battery': {'az': '🔋 Akkumulyator oturub', 'ru': '🔋 Сел аккумулятор', 'en': '🔋 Dead battery'},
  'sosTag_chain': {'az': '⛓ Zəncir qırılıb', 'ru': '⛓ Порвалась цепь', 'en': '⛓ Broken chain'},
  'sosTag_start': {'az': '🔑 İşə düşmür', 'ru': '🔑 Не заводится', 'en': "🔑 Won't start"},
  'sosTag_crash': {'az': '💥 Qəza', 'ru': '💥 Авария', 'en': '💥 Crash'},
  'sosTag_other': {'az': '🛠 Başqa', 'ru': '🛠 Другое', 'en': '🛠 Other'},

  // ── Emergency contacts nudge ──
  'noContactsTitle': {'az': 'Təcili kontakt yoxdur', 'ru': 'Нет экстренных контактов', 'en': 'No emergency contacts'},
  'noContactsSub': {'az': 'Qəza olsa, heç kimə SMS getməz', 'ru': 'При аварии SMS никому не уйдёт', 'en': 'If you crash, no one gets an SMS'},
  'noContactsBody': {
    'az': 'Qəza olsa, heç kimə SMS getməyəcək. Ən azı bir nömrə əlavə edin.',
    'ru': 'При аварии SMS никому не уйдёт. Добавьте хотя бы один номер.',
    'en': 'If you crash, no one gets an SMS. Add at least one number.'
  },
  'addContact': {'az': 'Əlavə et', 'ru': 'Добавить', 'en': 'Add'},

  // ── Sign-up without a phone ──
  'noPhoneTitle': {'az': 'Nömrəsiz davam edək?', 'ru': 'Продолжить без номера?', 'en': 'Continue without a number?'},
  'noPhoneBody': {
    'az': 'SOS göndərəndə köməyə gələnlər sizə zəng edə bilməyəcək. Nömrə yalnız köməyə gələnlərə görünür.',
    'ru': 'Когда вы отправите SOS, помощники не смогут вам позвонить. Номер видят только те, кто едет на помощь.',
    'en': "When you send an SOS, helpers won't be able to call you. Only people coming to help see your number."
  },
  'addNumber': {'az': 'Nömrə əlavə et', 'ru': 'Добавить номер', 'en': 'Add number'},
  'continueNoPhone': {'az': 'Nömrəsiz davam et', 'ru': 'Без номера', 'en': 'Skip for now'},
  // ── Welcome (ElectroGarage edition) ──
  // Upper case written out: Dart's toUpperCase() turns Azerbaijani "i" into "I", not "İ".
  'welcomeBig1': {'az': 'YOLDA HEÇ KİM', 'ru': 'НА ДОРОГЕ НИКТО', 'en': 'NOBODY IS LEFT'},
  'welcomeBig2': {'az': 'TƏK QALMIR', 'ru': 'НЕ ОДИН', 'en': 'ALONE ON THE ROAD'},
  'welcomeSub': {
    'az': 'Motorçular, ustalar, evakuatorlar və Electro Garage: hamısı bir tətbiqdə.',
    'ru': 'Мотоциклисты, мастера, эвакуаторы и Electro Garage — всё в одном приложении.',
    'en': 'Riders, mechanics, tow trucks and Electro Garage, all in one app.'
  },
  'featSos': {'az': 'SOS: yaxındakılar gəlir', 'ru': 'SOS: помогут те, кто рядом', 'en': 'SOS: riders nearby come'},
  'featHelp': {'az': 'Usta və evakuator', 'ru': 'Мастер и эвакуатор', 'en': 'Mechanic and tow'},
  'egProject': {'az': 'layihəsi', 'ru': 'проект', 'en': 'project'},

  // ── Electro Garage (Market tab), copy as on electrogarage.az ──
  // Upper case written out where shown in caps: toUpperCase() breaks Azerbaijani "İ".
  'egSegAds': {'az': 'Elanlar', 'ru': 'Объявления', 'en': 'Listings'},
  'egHeroKicker': {
    'az': 'VMOTO SUPER SOCO ELEKTRİK MOTOSİKLETLƏRİ · BAKI',
    'ru': 'ЭЛЕКТРОМОТОЦИКЛЫ VMOTO SUPER SOCO · БАКУ',
    'en': 'VMOTO SUPER SOCO ELECTRIC MOTORCYCLES · BAKU'
  },
  'egHeroL1': {'az': 'SƏSSİZ. GÜCLÜ.', 'ru': 'ТИХО. МОЩНО.', 'en': 'SILENT. POWERFUL.'},
  'egHeroL2': {'az': '100% ELEKTRİK.', 'ru': '100% ЭЛЕКТРО.', 'en': '100% ELECTRIC.'},
  'egHeroSub': {
    'az': 'Bakıda Super Soco elektrik motosikletləri: 3 900 ₼-dan. Servis, ehtiyat hissələri və test sürüşü bizdə.',
    'ru': 'Электромотоциклы Super Soco в Баку: от 3 900 ₼. Сервис, запчасти и тест-драйв у нас.',
    'en': 'Super Soco electric motorcycles in Baku from 3 900 ₼. Service, spare parts and test rides with us.'
  },
  'egSeeModels': {'az': 'Modellərə bax', 'ru': 'Смотреть модели', 'en': 'See models'},
  'egWriteWa': {'az': 'WhatsApp-da yaz', 'ru': 'Написать в WhatsApp', 'en': 'Write on WhatsApp'},
  'egNow': {'az': 'İNDİ ANBARDA', 'ru': 'СЕЙЧАС В НАЛИЧИИ', 'en': 'IN STOCK NOW'},
  'egM1': {'az': '100% ELEKTRİK', 'ru': '100% ЭЛЕКТРО', 'en': '100% ELECTRIC'},
  'egM2': {'az': 'SIFIR EMİSSİYA', 'ru': 'НОЛЬ ВЫБРОСОВ', 'en': 'ZERO EMISSIONS'},
  'egM3': {'az': 'SƏSSİZ SÜRÜŞ', 'ru': 'ТИХАЯ ЕЗДА', 'en': 'SILENT RIDE'},
  'egM4': {'az': 'EVDƏ ŞARJ', 'ru': 'ЗАРЯДКА ДОМА', 'en': 'CHARGE AT HOME'},
  'egM5': {'az': 'AŞAĞI XƏRC', 'ru': 'НИЗКИЕ РАСХОДЫ', 'en': 'LOW RUNNING COST'},
  'egM6': {'az': 'SERVİS VƏ EHTİYAT HİSSƏLƏRİ', 'ru': 'СЕРВИС И ЗАПЧАСТИ', 'en': 'SERVICE AND SPARE PARTS'},
  'egMostChosen': {'az': 'ƏN ÇOX SEÇİLƏNLƏR', 'ru': 'САМЫЕ ПОПУЛЯРНЫЕ', 'en': 'MOST CHOSEN'},
  'egMostChosenTitle': {'az': 'TC və TSx — anbarda, hazır', 'ru': 'TC и TSx — в наличии', 'en': 'TC and TSx — in stock, ready'},
  'egMostChosenText': {
    'az': 'Bakıda ən çox sevilən iki modelimiz. Gəl, bax, test et və elə həmin gün sür.',
    'ru': 'Две самые любимые модели в Баку. Приходите, смотрите, тестируйте и уезжайте в тот же день.',
    'en': 'Our two most loved models in Baku. Come, look, test ride and ride away the same day.'
  },
  'egPopular': {'az': 'ƏN POPULYAR', 'ru': 'ХИТ', 'en': 'MOST POPULAR'},
  'egInStock': {'az': 'Anbarda var', 'ru': 'В наличии', 'en': 'In stock'},
  'egKm1': {'az': 'km · 1 batareya', 'ru': 'км · 1 АКБ', 'en': 'km · 1 battery'},
  'egKm2': {'az': 'km · 2 batareya', 'ru': 'км · 2 АКБ', 'en': 'km · 2 batteries'},
  'egPrice': {'az': 'QİYMƏT', 'ru': 'ЦЕНА', 'en': 'PRICE'},
  'egPriceRow': {'az': 'Qiymət', 'ru': 'Цена', 'en': 'Price'},
  'egCashDeal': {'az': 'Nağd alışda endirim', 'ru': 'Скидка при оплате наличными', 'en': 'Cash discount'},
  'egCashDealLower': {'az': 'nağd alışda endirim', 'ru': 'скидка за наличные', 'en': 'cash discount'},
  'egMore': {'az': 'Ətraflı bax', 'ru': 'Подробнее', 'en': 'View details'},
  'egMoreShort': {'az': 'Ətraflı', 'ru': 'Подробнее', 'en': 'Details'},
  'egOrder': {'az': 'Sifariş et', 'ru': 'Заказать', 'en': 'Order'},
  'egSeries': {'az': 'MODEL SERİYASI', 'ru': 'МОДЕЛЬНЫЙ РЯД', 'en': 'MODEL RANGE'},
  'egSeriesTitle': {'az': 'Hər üsluba bir Super Soco', 'ru': 'Super Soco на любой вкус', 'en': 'A Super Soco for every style'},
  'egSeriesText': {
    'az': 'Retro, şəhər, kafe-reyser, sport və skrembler — 5 model.',
    'ru': 'Ретро, город, кафе-рейсер, спорт и скрэмблер — 5 моделей.',
    'en': 'Retro, urban, café racer, sport and scrambler — 5 models.'
  },
  'egSpeedRange': {'az': '{speed} km/saat · {range} km-ə qədər', 'ru': '{speed} км/ч · до {range} км', 'en': '{speed} km/h · up to {range} km'},
  'egWhy': {'az': 'NİYƏ ELEKTRİK?', 'ru': 'ПОЧЕМУ ЭЛЕКТРО?', 'en': 'WHY ELECTRIC?'},
  'egWhyTitle': {'az': 'Daha az xərc, daha çox həzz', 'ru': 'Меньше расходов, больше удовольствия', 'en': 'Lower cost, more fun'},
  'egWhyText': {
    'az': 'Benzin, yağ dəyişmə və səs-küy olmadan — şəhər üçün ən ağıllı nəqliyyat.',
    'ru': 'Без бензина, замены масла и шума — самый разумный транспорт для города.',
    'en': 'No petrol, no oil changes, no noise — the smartest way around the city.'
  },
  'egCompare': {'az': 'MÜQAYİSƏ', 'ru': 'СРАВНЕНИЕ', 'en': 'COMPARE'},
  'egCompareTitle': {'az': 'Bütün modellər yan-yana', 'ru': 'Все модели рядом', 'en': 'All models side by side'},
  'egMaxSpeed': {'az': 'Maksimum sürət', 'ru': 'Макс. скорость', 'en': 'Top speed'},
  'egMaxSpeedShort': {'az': 'Maks. sürət', 'ru': 'Макс. скорость', 'en': 'Top speed'},
  'egRange1Row': {'az': 'Yürüş (1 batareya)', 'ru': 'Запас хода (1 АКБ)', 'en': 'Range (1 battery)'},
  'egRange2Row': {'az': 'Yürüş (2 batareya)', 'ru': 'Запас хода (2 АКБ)', 'en': 'Range (2 batteries)'},
  'egRange2Long': {'az': 'Yürüş (2 batareya ilə)', 'ru': 'Запас хода (2 АКБ)', 'en': 'Range (2 batteries)'},
  'egRangeShort': {'az': 'Yürüş', 'ru': 'Запас хода', 'en': 'Range'},
  'egWith1': {'az': '1 batareya ilə', 'ru': 'с 1 АКБ', 'en': 'with 1 battery'},
  'egWith2': {'az': '2 batareya ilə', 'ru': 'с 2 АКБ', 'en': 'with 2 batteries'},
  'egMaxPower': {'az': 'Maksimum güc', 'ru': 'Макс. мощность', 'en': 'Peak power'},
  'egMotorPower': {'az': 'Mühərrik gücü', 'ru': 'Мощность мотора', 'en': 'Motor power'},
  'egTorque': {'az': 'Fırlanma momenti', 'ru': 'Крутящий момент', 'en': 'Torque'},
  'egFullCharge': {'az': 'Tam şarj', 'ru': 'Полная зарядка', 'en': 'Full charge'},
  'egBattery': {'az': 'Batareya', 'ru': 'Батарея', 'en': 'Battery'},
  'egSeat': {'az': 'Oturacaq hündürlüyü', 'ru': 'Высота сиденья', 'en': 'Seat height'},
  'egRangeNote': {
    'az': '* Yürüş məsafəsi sürücülük tərzindən, sürətdən, yükdən və havadan asılı olaraq dəyişə bilər.',
    'ru': '* Запас хода зависит от стиля езды, скорости, нагрузки и погоды.',
    'en': '* Range depends on riding style, speed, load and weather.'
  },
  'egCalc': {'az': 'QƏNAƏT KALKULYATORU', 'ru': 'КАЛЬКУЛЯТОР ЭКОНОМИИ', 'en': 'SAVINGS CALCULATOR'},
  'egCalcTitle': {'az': 'Nə qədər qənaət edəcəksən?', 'ru': 'Сколько вы сэкономите?', 'en': 'How much will you save?'},
  'egCalcText': {
    'az': 'Benzinli motosikletlə müqayisədə illik yanacaq xərci.',
    'ru': 'Годовые расходы на топливо по сравнению с бензиновым мотоциклом.',
    'en': 'Yearly fuel cost compared with a petrol motorcycle.'
  },
  'egDailyKm': {'az': 'Gündə {n} km', 'ru': '{n} км в день', 'en': '{n} km a day'},
  'egFuelPrice': {'az': 'Benzin: {p} ₼/L', 'ru': 'Бензин: {p} ₼/л', 'en': 'Petrol: {p} ₼/L'},
  'egPetrolYear': {'az': 'Benzinli motosiklet / il', 'ru': 'Бензиновый мотоцикл / год', 'en': 'Petrol motorcycle / year'},
  'egElectricYear': {'az': 'Super Soco / il', 'ru': 'Super Soco / год', 'en': 'Super Soco / year'},
  'egSavedYear': {'az': 'İllik qənaət', 'ru': 'Экономия за год', 'en': 'Saved per year'},
  'egCalcNote': {
    'az': 'Hesablama: benzinli 3.5 L/100 km, elektrik 4.5 kVt·s/100 km, 0.10 ₼/kVt·s.',
    'ru': 'Расчёт: бензин 3.5 л/100 км, электро 4.5 кВт·ч/100 км, 0.10 ₼/кВт·ч.',
    'en': 'Based on: petrol 3.5 L/100 km, electric 4.5 kWh/100 km at 0.10 ₼/kWh.'
  },
  'egFaq': {'az': 'SUALLAR', 'ru': 'ВОПРОСЫ', 'en': 'FAQ'},
  'egFaqTitle': {'az': 'Tez-tez verilən suallar', 'ru': 'Частые вопросы', 'en': 'Frequently asked questions'},
  'egContact': {'az': 'ƏLAQƏ', 'ru': 'КОНТАКТЫ', 'en': 'CONTACT'},
  'egContactTitle': {'az': 'Gəl, test sürüşü et', 'ru': 'Приходите на тест-драйв', 'en': 'Come for a test ride'},
  'egCanBeYours': {'az': '{name} sənin ola bilər', 'ru': '{name} может стать вашим', 'en': 'The {name} can be yours'},
  'egContactText': {
    'az': 'Zəng edin və ya WhatsApp-a yazın — qiymət, rənglər və test sürüşü barədə dərhal məlumat verək. '
        'Ünvana gəlməzdən öncə görüş vaxtı təyin etməyiniz xahiş olunur.',
    'ru': 'Позвоните или напишите в WhatsApp — сразу расскажем о цене, цветах и тест-драйве. '
        'Пожалуйста, договоритесь о времени перед визитом.',
    'en': 'Call or write on WhatsApp and we will tell you about prices, colours and test rides right away. '
        'Please book a time before you visit.'
  },
  'egAddressLbl': {'az': 'ÜNVAN', 'ru': 'АДРЕС', 'en': 'ADDRESS'},
  'egPhoneLbl': {'az': 'TELEFON', 'ru': 'ТЕЛЕФОН', 'en': 'PHONE'},
  'egEmailLbl': {'az': 'E-POÇT', 'ru': 'E-MAIL', 'en': 'E-MAIL'},
  'egDeliveryLbl': {'az': 'ÇATDIRILMA', 'ru': 'ДОСТАВКА', 'en': 'DELIVERY'},
  'egCall': {'az': 'Zəng et', 'ru': 'Позвонить', 'en': 'Call'},
  'egAddress': {
    'az': 'Bakı, Xətai r., Həzi Aslanov qəs., 7-ci dairəvi',
    'ru': 'Баку, Хатаинский р-н, пос. Ази Асланова, 7-й круг',
    'en': 'Baku, Khatai district, Hazi Aslanov, 7th ring'
  },
  'egDelivery': {
    'az': 'Bakı daxili 50 ₼. Bakıdan kənara — zəng və ya WhatsApp ilə razılaşdırılır.',
    'ru': 'По Баку 50 ₼. За пределы Баку — по договорённости.',
    'en': 'In Baku 50 ₼. Outside Baku: agreed by phone or WhatsApp.'
  },
  'egSourceNote': {
    'az': 'Modellər, şəkillər və qiymətlər electrogarage.az saytından götürülüb. Yoldaş Moto — Electro Garage layihəsidir.',
    'ru': 'Модели, фото и цены взяты с electrogarage.az. Yoldaş Moto — проект Electro Garage.',
    'en': 'Models, photos and prices are from electrogarage.az. Yoldaş Moto is an Electro Garage project.'
  },
  'egOrderWa': {'az': 'WhatsApp ilə sifariş', 'ru': 'Заказать в WhatsApp', 'en': 'Order on WhatsApp'},
  'egOrderColor': {'az': 'Bu rəngdə sifariş et', 'ru': 'Заказать в этом цвете', 'en': 'Order in this colour'},
  'egPickColor': {'az': 'RƏNGİNİ SEÇ', 'ru': 'ВЫБЕРИ ЦВЕТ', 'en': 'PICK YOUR COLOUR'},
  'egColor': {'az': 'Rəng', 'ru': 'Цвет', 'en': 'Colour'},
  'egColors': {'az': 'Rənglər', 'ru': 'Цвета', 'en': 'Colours'},
  'egChkGift': {'az': 'Hədiyyə: 84V/10A şarj adapteri', 'ru': 'Подарок: зарядное 84V/10A', 'en': 'Gift: 84V/10A charger'},
  'egChk2h': {'az': 'Cəmi 2 saata 0–100% şarj', 'ru': '0–100% всего за 2 часа', 'en': '0–100% in just 2 hours'},
  'egChkBosch': {'az': 'Bosch mühərrik', 'ru': 'Мотор Bosch', 'en': 'Bosch motor'},
  'egChkTest': {'az': 'Test sürüşü imkanı', 'ru': 'Возможен тест-драйв', 'en': 'Test ride available'},
  'egChkService': {'az': 'Ehtiyat hissələri və servis bizdə', 'ru': 'Запчасти и сервис у нас', 'en': 'Spare parts and service with us'},
  'egChkHome': {
    'az': 'Batareyanı evdə adi rozetkadan şarj et',
    'ru': 'Заряжайте батарею дома от обычной розетки',
    'en': 'Charge the battery at home from a normal socket'
  },
  'egAbout': {'az': 'MODEL HAQQINDA', 'ru': 'О МОДЕЛИ', 'en': 'ABOUT THE MODEL'},
  'egGallery': {'az': 'QALEREYA', 'ru': 'ГАЛЕРЕЯ', 'en': 'GALLERY'},
  'egGalleryTitle': {'az': 'Yaxından bax', 'ru': 'Посмотрите ближе', 'en': 'Take a closer look'},
  'egGalleryText': {'az': 'Şəkli böyütmək üçün üzərinə toxun.', 'ru': 'Нажмите на фото, чтобы увеличить.', 'en': 'Tap a photo to enlarge it.'},
  'egSpecs': {'az': 'TEXNİKİ GÖSTƏRİCİLƏR', 'ru': 'ХАРАКТЕРИСТИКИ', 'en': 'SPECIFICATIONS'},
  'egSpecsTitle': {'az': 'Bütün rəqəmlər', 'ru': 'Все цифры', 'en': 'All the numbers'},
  'egOthers': {'az': 'DİGƏR MODELLƏR', 'ru': 'ДРУГИЕ МОДЕЛИ', 'en': 'OTHER MODELS'},
  'egOthersTitle': {'az': 'Bunlara da bax', 'ru': 'Посмотрите также', 'en': 'See also'},
  'egWaShop': {
    'az': 'Salam! Yoldaş Moto tətbiqindən yazıram. Super Soco modelləri barədə məlumat almaq istəyirəm.',
    'ru': 'Здравствуйте! Пишу из приложения Yoldaş Moto. Хочу узнать о моделях Super Soco.',
    'en': "Hello! I'm writing from the Yoldaş Moto app. I'd like to know about Super Soco models."
  },
  'egWaOrder': {
    'az': 'Salam! {name} modelini almaq istəyirəm ({price}). Mövcud rənglər və çatdırılma barədə məlumat verə bilərsiniz?',
    'ru': 'Здравствуйте! Хочу купить {name} ({price}). Подскажете о доступных цветах и доставке?',
    'en': "Hello! I'd like to buy the {name} ({price}). Could you tell me about available colours and delivery?"
  },
};
