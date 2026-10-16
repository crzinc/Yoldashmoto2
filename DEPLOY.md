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

## 3. Карты (обязательно)

Навигация и так открывается в Waze или Google Maps. Внутри приложения
маршрут рисуется прямой линией с примерным ETA, поэтому свой сервер
маршрутов не нужен (при желании можно указать OSRM в `ROUTING_URL`).

Нужны только **тайлы карты**: публичные серверы OSM и Esri запрещают
продовый трафик. Зарегистрируйтесь в [MapTiler](https://www.maptiler.com/)
(бесплатного тарифа хватит на старт) и укажите ключ в `MAPTILER_KEY`.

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
