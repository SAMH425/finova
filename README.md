# FINOVA

Finanzas personales y de pareja. Flutter + Supabase.

```
app/        Aplicación Flutter (iOS, Android, Web)
supabase/   Migraciones SQL, pruebas de RLS
docs/       Especificación, arquitectura, BD, seguridad, design system
```

## Poner en marcha

1. **Supabase**: crea un proyecto en supabase.com.
   ```bash
   npm i -g supabase
   supabase login
   supabase init            # crea supabase/config.toml (no toca las migraciones)
   supabase link --project-ref TU_REF
   supabase db push         # aplica supabase/migrations
   ```
   En *Authentication → URL Configuration* agrega `finova://auth-callback` a las URLs de redirección.
2. **App**:
   ```bash
   cd app
   cp env/dev.example.json env/dev.json   # pon tu URL y publishable key
   flutter pub get
   flutter run --dart-define-from-file=env/dev.json
   ```
3. **Pruebas**: `supabase/tests/run_local.sh` y `cd app && flutter test`.

Estado actual: ver `PROJECT_STATUS.md`.
