# Validation

The source-text editor uses the pinned PDFium universal arm64/x86_64 library in addition to Apple SDKs. Verified locally on Apple Silicon with Swift 6 and the installed macOS SDK:

- Release `xcodebuild` completed successfully for arm64.
- `Tools/verify_native.sh` passed. It exercises PDF coordinate round-trips at 0/90/180/270°, ruler pan/zoom geometry, two-finger scrolling, cursor-anchored magnification within native clip alignment, live text changes, saved opacity and callout associations, synthetic annotation drag/resize/Delete events, page insertion/deletion/duplication, PDF reopen, and panel state invariants.
- Saved editor metadata is hidden and non-printing. Visible annotations remain standard PDF annotations.
- Source-content checks cover searchable Cyrillic replacement, removal of the old text without an overlay annotation, insertion/deletion, vector preservation, and editing imported PDF content. Clipboard serialization and light/dark palette checks are included.
- Text-block regressions cover fragmented words, paragraph wrapping, separate columns, CAD duplicate drawing passes, explicit Unicode punctuation mappings, and text scopes spanning several content streams.
- A private 36-page CAD sample was checked separately on pages 1 and 3. All visible characters outside the edited block and 443 / 22,220 vector paths respectively survived reopening. Rendered pages were also inspected. The private sample is not distributed or uploaded.
- In-page editing checks cover rich text selection, partial size/color/bold changes, PDF-space movement/rotation, field stretching, source persistence and editor cleanup.
- Empty vector previews contain a valid content stream; the CoreGraphics empty-/Contents diagnostic no longer appears in native checks.
- Font catalog checks include every available system family and embedded PDF font names; system collection fonts survive saving/reopening with searchable text. Editor/viewport clipping and transparent editing are checked. Thumbnail target-specific commands and vertical centering of short pages are checked.
- An interactive preview opened the private CAD sample, showed text frames and in-place handles, switched document/text properties, displayed 984 installed/PDF font entries, and displayed the thumbnail context menu. The original sample was not saved.
- First-party source whitespace and shell syntax checks passed; upstream license files are retained verbatim.
- App signing and `codesign --verify --strict` passed with an ad-hoc signature during packaging validation.

The local execution sandbox prevents `hdiutil` from starting `hdiejectd`; disk-image creation returns “Device not configured.” The mounted-volume and UDZO steps therefore run in the included GitHub Actions workflow or a normal macOS Terminal session. This limitation does not indicate a Swift compilation failure.

The native checks use a hidden window and synchronous PDFKit operations. Physical trackpad gestures and a full interactive GUI session should also be checked on the release machine. Public Gatekeeper-trusted distribution requires an installed Developer ID certificate and notarization credentials; the pipeline supports both through environment variables.

Expanded ribbon regressions cover configured markup opacity and line grouping; all implemented drawing subtypes; saved notes, stamps, URL links and widget values; bookmark sorting/merging, undo/redo targets, searchable TOC pages and PDF image insertion. The serializer copies current pages rather than cached in-memory output, keeps bookmark records separately, normalizes empty content stream arrays and atomically replaces local files. Source annotation metadata remains hidden/non-printing. Universal build and separate native Intel CI checks are included.

Version 1.1 adds tests for pinch zoom direction/clamping, raster reuse across nearby sizes, and invalidation after document changes. Thumbnail gesture events are coalesced and confined to the panel bounds.

Hover zoom routes by screen-pointer location rather than the first responder. Native checks cover accumulated PDF and thumbnail gesture deltas without changing focus. During a gesture the thumbnail cache scales the existing page raster; detail upgrades after 180 ms without new events. Small thumbnails use proportionately smaller rasters to avoid cache eviction while showing a dense grid. PDF zoom performs one document layout per coalesced batch.

Version 1.1.1 runtime regressions exercise 1,104 repeated ruler formatting passes, integer/fractional/negative/zero labels in RU/EN, and actual SwiftUI Canvas rendering. Embedded-text reading uses a read-only PDFium document and is tested on blank pages and searchable text. Native window/panel updates and popover completion are deferred; the animation and automatic text completion/Writing Tools are disabled in the native PDF text editors. These checks do not assert that OS-owned linkd/TextRecognition services are healthy.

The macos-15-intel VM aborts inside Apple MTLLoader during offscreen ImageRenderer work (`Target device architecture is nil`). Only this offscreen SwiftUI image check is skipped on Intel CI; it remains enabled on physical/local machines and Apple Silicon CI. All label-formatting, native PDF geometry, text editing and persistence checks run on Intel.

## Значки интерфейса 1.1.2

Нативная проверка перебирает команды всех 13 вкладок ленты. Проверяются системные компоненты составного значка «Добавить закладку», доступность разрешённых имён и стабильность кэшированного заменителя для отсутствующего значка. Эти проверки выполняются также на Intel CI. Аудит текущего SDK выявил единственное отсутствующее имя среди 133 проверенных — `bookmark.badge.plus`, теперь удалённое из интерфейса.

## Version 1.2

New native regressions cover:

- the ten-file cap, deduplication, ordering, persisted sizes/dates and recent-file resolution in isolated UserDefaults;
- blank-document creation without adding unsaved files to history, and license access without an open document;
- release version comparisons and malformed tag rejection;
- page range validation, independent margins with atomic rejection of invalid input, field alignment and replacement bookmark targets;
- shared source/Undo bytes, content invalidation, and presentation changes that retain caches;
- repeated native form value edits without a ribbon refresh, repeated annotation content/bounds changes, and live bookmark/attribute persistence;
- performance measurement on a private PDF using temporary outputs only, plus preservation of searchable characters and vector/image object counts on all pages after a synthetic annotation save.

`BOTPLUS_BENCH_PDF`, `BOTPLUS_BENCH_PAGES`, and `BOTPLUS_BENCH_REPORT` opt into the benchmark; `BOTPLUS_CHECK_OPTIMIZATION=-O` selects optimized compilation. `BOTPLUS_TRACE_SERIALIZATION=1` separates page-copy, writer and normalization timing. No extracted text or source path is written to the JSON report. Test history stores use separate preferences and never replace the user's recent-file list.

The benchmark measures synchronous engine operations and cache reuse, not interactive frame rates or physical gestures. Cold page catalogs and font discovery can still take time. The shipping writer preserves streams only for an opened complete PDF whose original page identities/order, outline and document attributes are unchanged. It writes to a new temporary URL, reads the output, then atomically replaces the destination. Changed page graphs, outlines/attributes and restored/source-edited documents use an independent current page graph. Experiments with reconstructed byte-backed writers were rejected because tests caught stale forms, annotations and outlines. Structural cases remain more expensive. Native checks also exercise repeated widget edits with the stream-preserving writer and its fallback after outline/page changes.

## Version 1.3

New checks cover source-object selection inside fills and on diagonal paths, rejection of false bounding-box hits, movement/rotation/style persistence, preservation of unrelated text/paths, image replacement and rendered opacity pixels, vector clipboard export/import, one-click drag and inspector activation, Undo, disabled document commands and page boundaries, modal/floating-window ownership policy, and zoom 5–2000%. The in-place editor still receives native text hits without probing PDFKit in object/hand modes. Synthetic events and policy checks do not reproduce physical pinch hardware; interactive wheel/slider checks supplement them.

The README image was captured from an isolated signed preview application with its own empty preference domain. It shows the actual application UI with no document or private recent-file metadata. The preview is not the user's installed application and does not close its windows or drafts.

Interactive preview verified actual 500% and 65% status-slider zoom, activation of the source-image inspector, and a mouse drag changing X from 400 to 430 pt and Y from 300 to 284.62 pt. Only a generated fixture was used; no user document was saved. The CUA API does not synthesize physical pinch input, so hardware pinch still needs a device check.

## Проверки 1.5

- Один hover-router: основная PDF-область/миниатюры, перенос указателя, скрытые панели и перекрытие окна, без смены первого responder. Проверки вызывают тот же обработчик, что NSEvent monitor; аппаратный щипок отдельно не эмулирован.
- Splitter: изменение frame самого разделителя во время drag не меняет экранное смещение; обе стороны и ограничения ширины.
- Подписи: текст/рисунок/изображение, прозрачный край, динамические шаблоны, кодирование шаблона, вставка в PDF и чтение объекта после сохранения.

Редактор штампов проверен в отдельной GUI-сборке: динамическая дата отображается в предпросмотре; вставка выбирает графический объект и открывает его свойства. Обнаруженная вертикальная инверсия исправлена в общем коде вставки/замены и покрыта сравнением верхней/нижней половины изображения.

## Проверки 1.6

Планы диапазонов/порядка; прямые ссылки, внешние URL и иерархия закладок после извлечения; метаданные аннотаций; группы разделения и сохранность существующей папки; перестановка/повторное открытие/Undo; восстановление страницы/масштаба/центра и ветви истории без сериализации; PNG области на 144 DPI при поворотах 0/90/180/270; снимок не создаёт аннотаций. В тесте снимка используется фактический сериализатор приложения, а не PDFKit dataRepresentation, который на локальном SDK выдавал неправильную длину одного потока.

## Локальный прогон с личными PDF

Из корня проекта на macOS с Xcode выполните `./Tools/verify_native.sh --local`.
Путь к отчёту появится в Терминале после сборки. Отчёт в `/private/tmp` доступен
владельцу и может быть удалён системой при очистке временных файлов. Он содержит номера файлов и этапы ошибок. Отдельный локальный список содержит
имена файлов. Не прикладывайте эти файлы к задачам и публикациям.

Скрипт каждый раз обходит «Тестовую папку» и её подпапки, обрабатывает файлы независимо от регистра
расширения .pdf и пропускает символьные ссылки. Для каждого PDF
он запускает отдельный процесс на временной копии. Оригинал не передаётся
редактору. Сбой одного процесса не препятствует обработке следующего файла.
Пустая папка, ошибка теста или недоступность сетевой изоляции дают ненулевой
код завершения. Защищённые паролем файлы без разблокировки считаются ошибкой открытия.

На каждом PDF проверяются открытие и повторный выбор, размеры всех страниц,
миниатюра, извлечение первой и последней страниц в обратном порядке, поворот,
аннотация, отмена и повтор, вставка и замена контрольного текста, добавление,
перенос, замена и удаление контрольного изображения, запись и чтение копии.
Правки выполняются на первой странице. Изменения отдельных сценариев независимы.

Тестовые процессы запускаются через sandbox-exec с запретом сети. Обычная
команда `./Tools/verify_native.sh` и CI не читают личную папку. Правила Git
не управляют iCloud Drive, резервными копиями или сторонней синхронизацией.
Если Documents синхронизируется, храните проект и файлы на локальном томе
вне синхронизируемых каталогов.

### Синтетические сценарии EditorMatrix

| Проверка | Вариантов |
| --- | ---: |
| Создание, повторное чтение и удаление аннотаций | 288 |
| Снимки области с разным разрешением и прозрачностью | 72 |
| Обрезка и отклонение неверных полей | 72 |
| Разбиение и извлечение страниц в обратном порядке | 62 |
| Диапазоны, повторы и неверный ввод | 205 |
| Выравнивание полей формы | 18 |
| Вставка, замена и удаление текста | 72 |
| Перемещение, масштаб, поворот, замена и удаление изображения | 72 |

Это 861 параметризованный сценарий сверх основных нативных проверок.
Они не заменяют ручную проверку системных диалогов, физического сканера,
принтера и жестов на реальном трекпаде.
