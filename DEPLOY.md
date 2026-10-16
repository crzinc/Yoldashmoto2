# YoldashMoto — выкатка в прод

Код готов. Ниже то, что делается в ваших аккаунтах. Без пунктов, помеченных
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
3. **Auth.**
   - Authentication → Providers → **Phone**: включите и подключите
     SMS‑провайдера (Twilio, Vonage, MessageBird или Textlocal). Тогда
     номер подтверждается кодом и работает восстановление пароля.
   - Authentication → Rate Limits: ограничьте регистрации и SMS
     (например, 30 SMS в час на проект).
   - Если Phone‑провайдер пока не готов, соберите приложение с
     `AUTH_OTP=false`: останется старый вход «телефон + пароль» без
     подтверждения номера и без восстановления пароля. **Для прода это
     не рекомендуется.**
4. **Edge Functions.**
   ```bash
   supabase functions deploy delete-user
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
   update profiles set is_admin = true where phone = '+994XXXXXXXXX';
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

## 3. Карты (обязательно)

Публичные серверы OSM, Esri, OSRM и Nominatim запрещают продовый трафик,
поэтому без ключей приложение пользуется ими только в разработке.

- Зарегистрируйтесь в [MapTiler](https://www.maptiler.com/) и укажите
  ключ в `MAPTILER_KEY`. Через него пойдут тайлы (светлые и тёмные) и
  поиск мест.
- Маршруты и ETA: поднимите свой OSRM (Docker‑образ `osrm/osrm-backend`,
  данные Азербайджана с Geofabrik) или любой OSRM‑совместимый сервис и
  укажите его адрес в `ROUTING_URL`.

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
  - заполните Data safety;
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

- **Безопасность БД:**
  - закрыта эскалация до админа через INSERT в `profiles`;
  - телефон меняет только админ;
  - профиль создаётся триггером при регистрации;
  - история SOS и список откликнувшихся скрыты от посторонних;
  - статусы SOS меняются только через RPC;
  - лимиты: 5 SOS в час, один активный SOS, один активный заказ,
    10 заказов в час;
  - CHECK‑ограничения на статусы, цены и длины текстов;
  - загрузка файлов только в свою папку, с лимитами размера и типа;
  - один отзыв на заказ, рейтинг пересчитывается и при удалении отзыва;
  - RPC недоступны анонимам;
  - живые координаты мастера стираются, когда он уходит в офлайн;
  - cron‑задача для протухших данных;
  - недостающие индексы.
- **Push:** таблица `device_tokens`, триггер `ym_notify` вызывает Edge
  Function `notify`, та рассылает FCM‑пуши по радиусу и шлёт SMS
  экстренным контактам при аварии.
- **Клиент:**
  - SOS не уходит с выдуманными координатами;
  - офлайн‑очередь идемпотентна (id генерируется на устройстве), SOS
    старше часа из очереди не отправляется;
  - закрытие SOS проверяет ответ сервера;
  - «Я еду» сохраняется после перезапуска;
  - детектор аварий работает с выключенным экраном и только когда
    включён;
  - старт без ожидания сети;
  - OTP‑регистрация и восстановление пароля;
  - Sentry;
  - карты настраиваются ключами;
  - единицы измерения локализованы.
- **Платформы:**
  - id приложения `app.yoldashmoto` на Android и iOS;
  - release‑подпись через `key.properties`;
  - R8;
  - разрешения для foreground service;
  - `allowBackup=false` (токены сессии не попадают в облачный бэкап).
