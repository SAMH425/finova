# FINOVA — Design system

Código: `app/lib/design_system/`. Import único: `package:finova/design_system/design_system.dart`.

## Regla de oro
Los hexadecimales viven **solo** en `tokens/finova_colors.dart`. Los widgets leen colores semánticos con `context.palette` (un `ThemeExtension`).

## Color

| Token | Oscuro | Claro | Uso |
|---|---|---|---|
| background | #0B0D12 | #F6F7FB | Fondo de pantalla |
| surface | #131722 | #FFFFFF | Barras, campos |
| card | #191F2B | #FFFFFF | Tarjetas |
| border | #272E3A | #E3E6EE | Bordes y divisores |
| textPrimary | #F4F5F8 | #171A23 | Texto principal |
| textSecondary | #929AAA | #747D8C | Texto de apoyo |
| accent | #8B7CFF | #7161E8 | Acción principal, selección |
| positive | #35C991 | #1E9A6B* | Ingresos, progreso |
| negative | #F16C76 | #D2414D* | Gastos, errores, destructivo |
| warning | #E8B85D | #A87A1E* | Alertas de presupuesto |

\* En modo claro los semánticos se oscurecen para cumplir contraste AA sobre blanco (la spec no definía variantes claras).

Máximo un acento por pantalla. Verde/rojo solo con significado financiero, nunca decorativo.

## Tipografía
Fuente del sistema (SF Pro / Roboto) → respeta el tamaño de texto del SO. Cifras tabulares en todo el tema para que los importes se alineen.

| Estilo | Tamaño/peso | Uso |
|---|---|---|
| displayLarge | 40/700 | Patrimonio en dashboard |
| displayMedium | 32/700 | Títulos de pantallas de auth |
| headlineMedium | 24/600 | Saludo, títulos de sección |
| titleLarge/Medium | 20/600 · 16/600 | AppBar, tarjetas |
| bodyLarge/Medium/Small | 16 · 14 · 12 | Contenido |
| label* | 15/13/11 | Botones, metadatos |

## Espaciado, radios, movimiento
- Espaciado: 4 · 8 · 12 · 16 · 24 · 32 · 48. Margen de pantalla 16.
- Radios: 8 · 12 (campos, botones) · 16 (tarjetas) · 24 · pill.
- Movimiento: 120 / 200 / 320 ms, `easeOutCubic`. Nada que bloquee la navegación.

## Componentes (Fase 1)
- `FinovaButton` (principal / secundario, estado de carga accesible).
- `FinovaTextField` (validación al interactuar, autofill).
- `FinovaCard` (solo cuando agrupar aporta claridad).
- `FinovaEmptyState`, `FinovaErrorView` (con reintento).
- `MoneyText` (formato es-CO, color semántico opcional, lectura accesible "menos …").

## Próximos (Fase 2)
Hoja de registro rápido, teclado numérico de importes, selector de categoría con iconos, fila de movimiento, chip de cuenta, mini-gráfico (fl_chart), skeleton de carga.

## Accesibilidad
Objetivos táctiles ≥ 48 px, `Semantics` en botones con carga, tooltips en iconos, contraste AA, soporte de escalado de texto (probar hasta 200 %).
