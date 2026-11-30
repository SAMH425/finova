# FINOVA

Finanzas personales en Flutter para Android, Windows y iPhone. Los datos viven solo en el dispositivo (SQLite).

```
app/        Aplicación Flutter (Android, Windows; iOS y Web preparados)
supabase/   Diseño SQL + pruebas de privacidad para la futura sincronización de pareja
docs/       Especificación, arquitectura, BD, seguridad, design system
```

## Instalar
Desde https://github.com/SAMH425/finova/releases/latest:
- **Android**: `finova.apk`.
- **PC (Windows)**: descomprime `finova-windows.zip` y abre `finova.exe`.
- **iPhone**: `finova.ipa` sin firmar; instálalo con AltStore o Sideloadly.

Android y Windows se actualizan solos desde la app (Ajustes → Actualizaciones).

## Desarrollar
```bash
cd app
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # si cambias la BD
flutter test
flutter run
flutter build apk --release
```

Estado actual: `PROJECT_STATUS.md`.
