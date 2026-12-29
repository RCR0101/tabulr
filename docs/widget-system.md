# Tabulr widget guide

For a visual change, start at the smallest shared owner in the table below. For a new interaction, look for a widget that already owns the same keyboard, selection and dismissal rules. An exam date and an instructor can share a copy button even though their data comes from different places.

## Where to edit

| Change | Start here | What should stay with the caller |
| --- | --- | --- |
| Palette, brand shape, light and dark behaviour | [AppTheme and ThemeGeometry](../lib/models/app_theme.dart), [ThemeService](../lib/services/ui/theme_service.dart) | The selected theme. Use the ambient colour scheme in widgets. |
| Material buttons, chips, tabs, menus and fields across the app | The component themes in ThemeService | The action, active state, text and tooltip. Inspect local style overrides before changing defaults. |
| Spacing, input decoration, corners, motion and semantic colours | [AppDesign](../lib/utils/design_constants.dart) | Layout constraints and the space between sibling blocks. Pick a role such as card or input so themes can vary the shape. |
| Area-specific accent | [AreaAccent](../lib/utils/area_accent.dart) | Which workspace owns a route. AppDialog carries this across the navigator boundary. |
| Reusable layout or interaction | [Common widgets](../lib/widgets/common/) | Labels, typed values, event handlers and optional children. Keep repositories and writes out of the presentation API. |
| Course identity and status | [Course palette](../lib/widgets/timetable/course_palette.dart), [section controls](../lib/widgets/common/section_actions.dart), [swap highlighting](../lib/widgets/timetable/swap_highlight.dart) | The course, selected section, permissions, saved swatch and current plan. A palette change must preserve existing assignments. |
| Work in progress or durable state | [Admin edits](../lib/widgets/admin/admin_edits.dart), [StudentStore](../lib/services/core/plan_journal.dart), [device preferences](../lib/services/data/device_preferences.dart) | The editor owns the save snapshot and selection. Student records resolve account and campus. Legacy local settings keep their existing scopes. |

## Which differences are useful

| Need | Use | Variations and boundaries |
| --- | --- | --- |
| Commit, cancel or destructive action | [AppButton](../lib/widgets/common/app_button.dart) | Primary, secondary, ghost and danger describe emphasis. Compact and expanded describe layout. A null handler disables the action. Loading blocks activation and retains its accessible label. |
| Secondary tools | Themed TextButton, IconButton, OutlinedButton or FilledButton | Keep native focus, keyboard, icon and menu behaviour. Give standalone icons a tooltip. For a repeated domain action, share the behaviour as well as the style, as SectionPinButton does. |
| Interactive body | [TabulrSurface](../lib/widgets/common/tabulr_surface.dart) or [AppTappable](../lib/widgets/common/app_tappable.dart) | Canvas, panel and raised describe elevation. Use surface onTap for a whole card. AppTappable supports keyboard activation and draws hover over painted content. Prefer InkWell when the local Material already provides visible ink. Avoid two targets for the same action. |
| Heading | [SectionHeader](../lib/widgets/common/section_header.dart) | Default for a label, group for a caption or count, page for a main title and explanation. The same trailing slot takes a count or a sort button. Available width and text scale decide when it moves to another line. |
| Information, validation or recovery | [AppNotice](../lib/widgets/common/app_notice.dart) | Use a surface for standalone messages and inline inside an existing panel. Info, success, warning and error pair a symbol with colour. Keep an optional trailing action short. Use EmptyStateWidget for an empty page and a toast for transient feedback. |
| Search | [AppSearchField](../lib/widgets/common/app_search_field.dart) | Supply a controller for persisted text or external commands. Omit it for a transient modal. Dense changes geometry. Default clear resets text and reports an empty query. A custom onClear owns both operations. Debouncing, filters, scroll and results stay with the feature. |
| Form input | TextField or TextFormField with AppDesign.inputDecoration and fieldText | Use initialValue and a stable key for an editable repeated row. Use a controller if another action must read or change text. Keep validation, number formats and multiline input local. |
| Pick a value | [AppDropdown](../lib/widgets/common/app_dropdown.dart) | Compact filter or decorated form field. More than 12 plain-text items enable search. Rich menu items keep their own presentation. Desktop search anchors to the field. Phone search opens a sheet. |
| Change order | [AppSortButton](../lib/widgets/common/app_sort_button.dart) | An ordered map provides values and labels. Optional iconFor gives each order its own symbol. Dismissal and selecting the current order are no-ops. The caller handles persistence after the dialog closes. |
| Change scope | AppTabBar, ChoiceChip or FilterChip | Tabs switch panels. ChoiceChip selects one value. FilterChip adds or removes an independent condition. Keep bulk clear and undo with the filter model. |
| Long task | TileLoader or a skeleton for unknown work, determinate progress for known totals | Academic Drives owns token refresh, cancellation and retry. The common dialog owns presentation. Do not put transport or retry policy in a generic progress widget. |

## Choosing a route

All variants live in [app_dialog.dart](../lib/widgets/common/app_dialog.dart). The editor decides when to present a route. The route returns a typed result or null on dismissal.

| API | Use when | Example |
| --- | --- | --- |
| confirm, confirmLeave, input | A standard decision or a single value is enough | Delete, leave with unsaved edits, rename |
| adaptive | The content fits a single scrolling column with a fixed title and actions | Options, failed files, short forms |
| open with AppDialogFrame | The route needs a builder context, local state or asynchronous progress | Keyboard shortcuts, ZIP progress |
| panel | A bounded workspace owns a ListView, tabs or another scroll controller | Appearance and timetable stats |
| open with AppDialogFrame.panel | The feature must supply its own sizing or drag controller | Academic calendar and its draggable agenda |
| sheet | Placement at the bottom is intrinsic to the interaction on every size | Block details, section previews, workspace navigation, course picker |

Keep one scroll owner. A large lazy list belongs in a panel. The standard frame wraps its content in a scroll view. A sheet supplies the outer shape and safe area. Its content owns keyboard insets and bottom padding. A covered asynchronous route must finish its own route, never pop whatever is currently on top.

## Deciding whether to extract more

1. **Check the interaction first.** If the only difference is colour or corner radius, change the theme or AppDesign. If a screen repeats a title, trailing action and wrapping logic, reuse SectionHeader. Where a result type, state transition or accessibility rule repeats, share that behaviour.
2. **Choose the narrowest extension.** A named constructor can change layout, an enum can express mutually exclusive meaning and a child slot can supply feature content. Keep independent flags for independent states such as loading and expanded. Avoid switches named after screens or campuses in common widgets.
3. **Keep special cases explicit.** The registration companion is a separate browser window. It consumes a [shared JSON fixture](../test/fixtures/registration_companion.json) with Dart-owned mark states. The command palette handles focus and shortcuts across scopes. Timetable cells and Take Lite use custom drawing and motion. These have different interaction contracts.
4. **Check a real second consumer.** The three admin screens share save state and navigation guards. Loading a calendar and editing a degree structure still need separate data models. The three sort selectors share selection and dismissal. Storing a timetable order and sorting local files remain different operations.

## Shared controls and their owners

| Need | Starting point | Usage |
| --- | --- | --- |
| Adjust a Material button without replacing its interaction | [AppButtonStyles](../lib/widgets/common/app_button_styles.dart) | Use compact for density alone, inline for secondary text in rows, barAction for the editor app bar, toolbar for a height-aligned pair, prominent for a full-height action and formChoice for form tiles. The danger and filter methods read the active scheme. |
| Add items or remove a named item | AppInlineAction and AppRemoveButton in the same file | Removal needs a specific tooltip. [AdminAddChip](../lib/widgets/admin/admin_add_chip.dart) keeps the insertion point aligned with a wrapping collection of chips. |
| Select a compact label | [AppChoiceButton](../lib/widgets/common/app_action_row.dart) | The default serves sort choices and presets. The dense variant handles timetable days and hours. Material and its ink use the same chip radius. The caller owns single or multiple selection. |
| Activate or expand part of a surface | AppActionRow in the same file | Put insets inside the tap target. Set expanded or selected only when applicable. Nested actions such as starring a course remain separate controls. |
| Dismiss a message once or opt out | [AppNoticeBar](../lib/widgets/common/app_notice_bar.dart) | The announcement and disclaimer provide separate callbacks and settings. The bar reflows when the available width is too small for the scaled labels. |
| Keep shapes consistent under interaction | [AppDesign](../lib/utils/design_constants.dart) | pillBorderRadius keeps round end caps. blockBorderRadius constrains timetable blocks by height and is shared by live blocks, dashed alternatives and drag previews. A surface owns clipping. A separate foreground hover layer must match its painted child. |

## Deliberate exceptions

* Keep direct Material ink for controls with their own interaction model, including the grade menu, schedule grid, navigation tabs, single-switch rows and the command palette's keyboard highlight. A whole card normally uses TabulrSurface.onTap. A painted target can use AppTappable to keep hover visible over an opaque fill.
* Registration marks, reaction choices, timetable overlay controls and the Take Lite scene use state-specific colours or constrained sizes. Keep these rules close to the feature. For a new shared button role, check at least two independent uses and test the resulting disabled and focus states.
* Direct circular radii are for theme previews, which use the theme being previewed, the palette shell, a tiny day diagram, degree wall tiles and a Take Lite control.
* The [Take Lite foreground](../lib/widgets/take_lite_pair.dart) uses the landscape canvas and existing animation clock. Seat placement, colours and foreground details vary by campus. The pose and props are shared. Preserve the clear view of the landmark and check phone and desktop renders after reframing.

## Verification

Run `flutter test test/architecture_test.dart test/widgets/widget_system_test.dart test/widgets/shared_actions_test.dart test/lint/hover_tint_test.dart` for fast checks. Set `PREVIEW=1` on the widget test to write `test/goldens/widget_system_phone.png` and `test/goldens/widget_system_desktop.png`. These are local visual aids. The checks assert layout and interaction independently of the PNGs.

The matrix covers a 320 logical pixel phone with 1.4× text, reduced motion and a rounded dark theme, plus an 820 pixel wide light theme with sharper controls. It checks heading reflow, typed selection, sheet versus dialog, fixed panel headers while scrolling, controller ownership, keyboard activation and the loading label. For feature changes also run the screen tests, Flutter analysis and [browser checks](../e2e/README.md).

[Shared action tests](../test/widgets/shared_actions_test.dart) exercise independent nested actions, keyboard activation, scaled notice bars and matching theme geometry. Run `PREVIEW=1 flutter test test/widgets/take_lite_test.dart` for the six campus previews under `test/goldens`. The filenames end in `_minute.png` and `_minute_phone.png`.

[Architecture tests](../test/architecture_test.dart) protect shared route, dropdown and tab usage, keep direct preferences and backend access out of UI code and limit oversized files. After an intended change to a [reference image](../test/goldens/baselines), rerun its test with `--update-goldens` and look at the result before committing.
