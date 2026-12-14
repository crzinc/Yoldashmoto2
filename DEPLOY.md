# YoldashMoto — выкатка в прод

Код готов. Ниже то, что делается в ваших аккаунтах. Пошаговый порядок
публикации в Google Play с нуля — в `PUBLISH.md`. Без пунктов, помеченных
**обязательно**, публиковать нельзя.

## 1. Supabase (обязательно)

1. **SQL.** Выполните `supabase/schema.sql` целиком в SQL Editor. Файл
   идемпотентный, его можно запускать повторно на существующей базе.
   Локальная проверка: `supabase/tests/run.sh` (нужны Postgres и PostGIS,
   то же самое запускается в CI).
2. **Расширения.** Database → Extensions: включите `pg_cron` и `pg_net`.
   Затем ещё раз выполните `schema.sql`: он сам поставит задачу `ym-expire`
   (каждые 5 минут закрывает протухшие SOS и заказы и переводит
   пропавших мастеров в офлайн).
3. **Auth** (вход по логину и паролю, без SMS).
   - Authentication → Providers → **Email**: включите, а **Confirm email**
     выключите. Логин превращается во внутренний адрес
     `<логин>@users.yoldashmoto.app`, реальные письма не отправляются.
   - Authentication → Rate Limits: ограничьте число регистраций с одного IP.
   - **Забытый пароль:** пользователь пишет в поддержку, админ в
     Админка → Пользователи → «Выдать временный пароль» получает пароль и
     сообщает его. Пользователь меняет его в Профиль → Сменить пароль.
4. **Edge Functions.**
   ```bash
   supabase functions deploy delete-user
   supabase functions deploy admin-reset-password
   supabase functions deploy notify --no-verify-jwt
   supabase secrets set NOTIFY_SECRET=$(openssl rand -hex 32)
   supabase secrets set FCM_SERVICE_ACCOUNT="$(cat firebase-service-account.json)"
   # SMS контактам при аварии (необязательно, без них открывается SMS-композер):
   supabase secrets set TWILIO_ACCOUNT_SID=... TWILIO_AUTH_TOKEN=... TWILIO_FROM=+1...
   ```
5. **Связка БД → notify.** Выполните в SQL Editor (секрет тот же, что в
   `NOTIFY_SECRET`):
   ```sql
   insert into private.config values
     ('notify_url', 'https://<project-ref>.supabase.co/functions/v1/notify'),
     ('notify_secret', '<NOTIFY_SECRET>')
   on conflict (key) do update set value = excluded.value;
   ```
6. **Первый админ.**
   ```sql
   update profiles set is_admin = true where username = '<ваш логин>';
   ```

## 2. Push‑уведомления (обязательно для SOS при закрытом приложении)

1. Создайте проект Firebase и добавьте в него приложения Android
   (`app.yoldashmoto`) и iOS (`app.yoldashmoto`).
2. Значения ключей положите в `config/prod.json` (`FIREBASE_*`) или
   выполните `flutterfire configure`, чтобы получить нативные файлы.
3. Project settings → Service accounts → Generate key. Получившийся JSON
   передайте в секрет `FCM_SERVICE_ACCOUNT` (см. шаг 1.4).
4. **iOS:** загрузите APNs Auth Key (.p8) в Firebase → Cloud Messaging.
   В Xcode у Runner включите capability **Push Notifications** (файл
   entitlements уже подключён) и **Background Modes → Location updates,
   Remote notifications** (в `Info.plist` они уже прописаны).

## 3. Карты: Google Maps (обязательно)

Карта внутри приложения — Google Maps на Android и iOS (ночной стиль
включается сам по теме приложения). Навигация открывается в Waze
(«Ехать с Waze») или в Google Maps; Waze встроить в приложение нельзя.
Маршрут внутри приложения рисуется прямой линией с примерным ETA, свой
сервер маршрутов не нужен (при желании OSRM в `ROUTING_URL`).

1. [Google Cloud Console](https://console.cloud.google.com/) → проект →
   APIs & Services → Library: включите **Maps SDK for Android** и
   **Maps SDK for iOS**.
2. Credentials → Create credentials → API key, два ключа:
   - Android: Application restrictions → Android apps, пакет
     `app.yoldashmoto` + SHA‑1 вашего upload‑ключа и ключа Google Play App
     Signing; API restrictions → Maps SDK for Android.
   - iOS: Application restrictions → iOS apps, bundle id `app.yoldashmoto`;
     API restrictions → Maps SDK for iOS.
3. Пропишите ключи в `config/prod.json`:
   ```json
   "GOOGLE_MAPS_ANDROID_KEY": "AIza...",
   "GOOGLE_MAPS_IOS_KEY": "AIza..."
   ```
   Отдельно в нативные файлы ничего вписывать не нужно: Android берёт ключ
   из dart-defines в `android/app/build.gradle.kts` (манифест), iOS — в
   `AppDelegate.swift` через `Info.plist` (`DartDefines`). Для запуска из
   Android Studio / Xcode передайте тот же
   `--dart-define-from-file=config/prod.json`.
4. Без ключа карта в debug-сборке показывает заглушку, а release-сборка не
   запустится (экран ошибки конфигурации).

Адрес под пином в SOS берётся из системного геокодера (Android / iOS),
ключ для него не нужен.

## 3a. Платежи: только Google Play Billing (обязательно)

> Пошаговая настройка и тест на примере буста за 1 ₼ — в `PAYMENTS.md`.

Все платные функции продаются **только через Google Play Billing**. Других
способов оплаты в приложении нет (Epoint и привязка карт удалены). Приложение
ничего не выдаёт само: каждый токен покупки проверяет Edge Function `billing`
через Google Play Developer API, применяет его в БД и завершает
(consume / acknowledge). Покупка, прерванная на середине (приложение убито,
нет сети), довершается при следующем запуске.

| Product ID | Тип | Что даёт |
|---|---|---|
| `ym_mechanic_page` | подписка | Страница мастера в каталоге и на карте, приём заказов |
| `ym_tow_page` | подписка | Страница эвакуатора в каталоге |
| `ym_listing_vip_7d` | разовый (consumable) | VIP объявления на 7 дней: вверху маркета, значок, рамка |
| `ym_listing_vip_30d` | разовый (consumable) | VIP на 30 дней (сроки суммируются) |
| `ym_listing_boost` | разовый (consumable) | Буст: 30 дней выше всех обычных объявлений (1 ₼, сроки суммируются) |
| `ym_page_top_7d` | разовый (consumable) | ТОП страницы мастера / эвакуатора на 7 дней |

Цены задаются **только в Play Console** (приложение показывает их
локализованными из Google Play), менять можно без релиза.

1. **Play Console → Монетизация → Продукты.**
   - *Подписки:* создайте `ym_mechanic_page` и `ym_tow_page`, у каждой base
     plan `monthly` (автопродление, 1 месяц). Для бесплатного месяца добавьте
     offer *Free trial* 1 месяц с правом «Новые клиенты» — Google сам следит,
     чтобы пробный период давался один раз. Включите grace period (7 дней) и
     account hold — пока идёт grace period, страница остаётся открытой.
   - *Разовые продукты:* создайте четыре consumable из таблицы.
   - Продукты видны приложению только после загрузки сборки хотя бы во
     внутреннее тестирование.
2. **Сервисный аккаунт для проверки покупок.** Google Cloud (проект,
   связанный с Play Console) → включите *Google Play Android Developer API* →
   создайте сервисный аккаунт и JSON‑ключ. Play Console → Пользователи и
   разрешения → пригласите e‑mail аккаунта с правами *Просмотр финансовых
   данных* и *Управление заказами и подписками*.
3. **Функция и секреты:**
   ```bash
   supabase functions deploy billing --no-verify-jwt
   supabase secrets set PLAY_SERVICE_ACCOUNT="$(cat play-service-account.json)" \
     PLAY_PACKAGE_NAME=app.yoldashmoto \
     PLAY_RTDN_SECRET=$(openssl rand -hex 24)
   ```
   (`NOTIFY_SECRET` уже задан на шаге 1.4, функция использует его же.)
4. **Real‑time developer notifications** (продления, отмены, возвраты,
   отложенные платежи). Google Cloud → Pub/Sub: создайте topic
   `play-billing`, дайте `google-play-developer-notifications@system.gserviceaccount.com`
   роль *Pub/Sub Publisher*. Создайте **push**‑подписку на URL
   `https://<project-ref>.supabase.co/functions/v1/billing?rtdn=<PLAY_RTDN_SECRET>`.
   Play Console → Монетизация → Настройка монетизации → укажите topic и
   нажмите «Отправить тестовое уведомление».
5. **Почасовая сверка подписок** (на случай пропущенного уведомления):
   ```sql
   insert into private.config values
     ('billing_url', 'https://<project-ref>.supabase.co/functions/v1/billing')
   on conflict (key) do update set value = excluded.value;
   ```
   Затем выполните `schema.sql` ещё раз: задача `ym-billing` (каждый час)
   поставится сама, если включён `pg_cron`. Ручной прогон:
   `select public.billing_tick();`
6. **Проверка.** Play Console → Настройки → Тестирование лицензий: добавьте
   свой Google‑аккаунт. Установите сборку из внутреннего тестирования,
   войдите мастером, оформите подписку (тестовая карта) — страница должна
   открыться без админки. Купите VIP для объявления — оно поднимется наверх
   со значком VIP. В админке на дашборде видны подписки, VIP и покупки
   (тестовые покупки в выручку не считаются).

Как работает выдача:
- Подписка → таблица `subscriptions` (зеркало состояния Google Play) →
  `billing_apply` открывает или скрывает страницу. Страница публична, пока
  подписка `active`, `grace` или `canceled` (автопродление выключено, но срок
  оплачен).
- Разовая покупка → `billing_grant` (один раз на токен). Если объявление
  или страница к моменту покупки удалены, деньги возвращаются автоматически.
  Возврат или chargeback (`voided`) забирает оплаченные дни обратно.
- Цель покупки (какое объявление / страница) и владелец записываются в
  саму покупку Google Play (`obfuscatedAccountId` / `obfuscatedProfileId`),
  сервер берёт их оттуда, а не из запроса приложения.
- На iOS и в вебе покупки не предлагаются (подписка, оформленная на
  Android, работает и там).

Мастера и эвакуаторы, которые были одобрены до подписок, получили 30 дней
бесплатно с момента миграции и видят в приложении «Оформите подписку».

## Как зайти в админку

1. Один раз назначьте себя админом (SQL Editor):
   ```sql
   update profiles set is_admin = true where username = '<ваш логин>';
   ```
2. В приложении (на телефоне или в браузере) на стартовом экране, внизу,
   нажмите **«Вход для администратора»** и войдите своим логином и паролем.
   Если вы уже вошли, на главной карте слева появится кнопка 🛡; админка
   также открывается по адресу `/admin`.
3. В админке: **Страницы** — все мастера и эвакуаторы со статусом подписки,
   нажатие приостанавливает или возвращает страницу. **Пользователи** —
   блокировка и временный пароль. **Объявления**, **Жалобы**, **Настройки**.

## 4. Мониторинг

Создайте проект в Sentry (тип Flutter) и укажите DSN в `SENTRY_DSN`.
Номера телефонов и имена в Sentry не отправляются, только id пользователя.

## 5. Сборка

```bash
cp config/prod.example.json config/prod.json   # заполните значения
flutter build appbundle --release --dart-define-from-file=config/prod.json \
  --obfuscate --split-debug-info=build/symbols
flutter build ipa --release --dart-define-from-file=config/prod.json \
  --obfuscate --split-debug-info=build/symbols
```

Release‑сборка без `SUPABASE_URL`/`SUPABASE_ANON_KEY` не запустится:
показывается экран ошибки конфигурации вместо демо‑данных.

**Подпись Android (обязательно).**
```bash
keytool -genkey -v -keystore ~/upload-keystore.jks -keyalg RSA -keysize 2048 \
  -validity 10000 -alias upload
```
Создайте `android/key.properties` (он в `.gitignore`):
```
storeFile=/Users/<you>/upload-keystore.jks
storePassword=...
keyAlias=upload
keyPassword=...
```
Сохраните keystore и пароли в надёжном месте: без них обновления в
Google Play выпустить нельзя.

## 6. Сторы

- **Privacy Policy** опубликуйте по публичному URL. В ней должны быть:
  геолокация (в том числе фоновая при включённом детекторе аварий),
  телефон, экстренные контакты (хранятся на сервере для SMS при аварии),
  фото, удаление аккаунта (Профиль → Удалить аккаунт).
- **Google Play:**
  - заполните Data safety (покупки: история покупок, обрабатывает Google Play);
  - заполните декларацию Foreground service (тип location: детектор
    аварий) и приложите видео;
  - в декларации фоновой геолокации объясните, что это функция
    безопасности, которая включается и выключается пользователем.
- **App Store:**
  - в App Review Notes объясните фоновую геолокацию (детектор аварий);
  - дайте тестовый аккаунт и укажите, как проверить SOS.
- **Иконки и сплэш:** замените стандартные иконки Flutter (например,
  пакетом `flutter_launcher_icons`).

## Что изменилось в этой ветке (кратко)

- **Аккаунты:**
  - вход по логину и паролю, без SMS;
  - телефон необязателен для райдера и обязателен для мастера и
    эвакуатора;
  - смена пароля в профиле;
  - сброс пароля делает админ;
  - старые аккаунты, созданные по телефону, по‑прежнему входят, если
    ввести номер.
- **Безопасность БД:**
  - закрыта эскалация до админа;
  - логин меняет только админ;
  - история SOS и список откликнувшихся скрыты от посторонних;
  - лимиты на SOS и заказы;
  - CHECK‑ограничения;
  - файлы загружаются только в свою папку;
  - один отзыв на заказ;
  - cron‑задача для протухших данных;
  - индексы.
- **Push:** `device_tokens`, триггер `ym_notify` и Edge Function
  `notify`, рассылка по радиусу.
- **Платежи:** только Google Play Billing — подписки страниц мастера и
  эвакуатора (с пробным периодом), VIP 7/30 дней и «поднять» для
  объявлений, ТОП для страниц; серверная проверка, RTDN, возвраты.
- **Формы:**
  - место мастерской и база эвакуатора выбираются на карте;
  - фото мастерской;
  - фото объявлений с камеры или из галереи, ошибки загрузки видны
    пользователю;
  - просмотр фото на весь экран;
  - телефон в объявлении;
  - проверка года и цены.
- **Исправления:**
  - SOS и вызов мастера без GPS не уходят в центр Баку;
  - битая ссылка `/services`;
  - «99 km» у мастеров без координат;
  - маркер моего SOS стоит там, где SOS отправлен;
  - переключатель «Свободен» у эвакуатора больше не затирает его адрес;
  - результаты отмены, подтверждения и удаления проверяются;
  - кнопка «Пожаловаться» на мастера и эвакуатора;
  - убран переключатель, который ни на что не влиял.
- **Платформы:**
  - id приложения `app.yoldashmoto`;
  - release‑подпись;
  - R8;
  - фоновая детекция аварий;
  - Sentry;
  - CI.
