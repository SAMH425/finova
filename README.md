# FINOVA

Finanzas personales en Flutter. Los datos viven solo en el celular (SQLite).

```
app/        Aplicación Flutter (Android, iOS, Web)
supabase/   Diseño SQL + pruebas de privacidad para la futura sincronización de pareja
docs/       Especificación, arquitectura, BD, seguridad, design system
```

## Instalar
Descarga `finova.apk` desde https://github.com/SAMH425/finova/releases/latest e instálalo en Android. Cada cambio en `main` publica una versión nueva.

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
