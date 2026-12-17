# Supabase → Frankfurt köçürməsi

Supabase layihənin regionunu dəyişə bilmir. Ona görə Frankfurtda (eu-central-1)
**yeni layihə** açırıq və hər şeyi ora köçürürük. Köhnə layihə köçürmə bitənə
qədər işləməyə davam edir, istifadəçilər heç nə hiss etmir.

Köçənlər: bütün cədvəllər və məlumat, istifadəçilər (parolları ilə birlikdə), şəkillər
(Storage), RLS qaydaları, trigger-lər, realtime, cron işləri və Edge Functions ilə onların
secret-ləri. Bazadakı köhnə linklər (`<köhnə>.supabase.co`) yenisinə dəyişdirilir.

Köçməyənlər: girişlər (session). Hər kəs app-ı yenilədikdən sonra bir dəfə yenidən daxil olur.

## Bir dəfəlik hazırlıq

1. Supabase-də **yeni layihə** açın. Region: **Central EU (Frankfurt)**. Güclü baza parolu
   seçin və saxlayın.
2. `.env.example` → `.env` kopyalayın və doldurun. Bağlantı sətirləri:
   Dashboard → **Connect** → **Session pooler**.
3. `functions.env.example` → `functions.env` kopyalayın. Dəyərlər köhnə layihədə:
   Edge Functions → Secrets (və ya Amer-in faylı).
4. Bir dəfə: `npx supabase login` (brauzerdə özünüz daxil olun).
5. Yeni layihədə Authentication → Providers / URL Configuration / SMS ayarlarını
   köhnədəki kimi qurun. Bunlar bazada deyil, dashboard-dadır.

`.env` və `functions.env` git-ə düşmür. Onları heç yerə göndərməyin.

## Sınaq köçürməsi (istifadəçilər üçün heç nə dəyişmir)

```bash
./1-dump.sh          # köhnədən oxuyur (köhnəyə heç nə yazmır)
./2-restore.sh       # yeniyə yazır
node 3-storage.mjs   # şəkilləri köçürür
./4-functions.sh     # funksiyalar + secret-lər
./5-verify.sh        # sətir sayları eynidirmi, köhnə link qalıbmı
```

Sonra app-ı yeni ünvanla (`config/prod.json` → `SUPABASE_URL`, `SUPABASE_ANON_KEY`)
öz telefonunuzda sınayın. Saytı da Vercel preview-da sınayın.

## Əsl keçid (kəsilmə ~10–15 dəqiqə)

1. App-ın "yeniləmə lazımdır" ekranlı versiyası App Store-da olmalıdır.
2. Köhnə layihədə yazmanı dayandırın (köhnə app-lara "yeniləyin" göstərilir).
3. Təzə məlumatı köçürün:
   ```bash
   ./1-dump.sh
   ./2-restore.sh --data   # yenidəki sınaq məlumatını silib təzəsini yükləyir
   node 3-storage.mjs      # yalnız yeni şəkilləri köçürür
   ./5-verify.sh
   ```
4. Vercel-də `NEXT_PUBLIC_SUPABASE_URL` / `NEXT_PUBLIC_SUPABASE_ANON_KEY` dəyişin və saytı deploy edin.
5. Google Play RTDN (Pub/Sub push) ünvanını yeni `.../functions/v1/billing?rtdn=...` ilə əvəz edin.
6. Köhnə layihəni bir neçə həftə saxlayın, sonra pauzaya qoyun.
