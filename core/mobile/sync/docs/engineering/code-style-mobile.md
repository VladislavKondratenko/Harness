# Mobile app code style

> Managed Harness file: do not edit in the project. Project supplement: `docs/engineering/local/code-style-mobile.md`,
> if present; it wins on conflict.
>
> **Draft.** The rules are still being worked out on a working app, so they will change more often than the rest.

Stack: Kotlin Multiplatform + Compose Multiplatform (Android and iOS), Material 3 with its own theme, ViewModel +
`StateFlow`, Koin, kotlin.test. The app is in `mobile/`, exact versions only in `mobile/gradle/libs.versions.toml`.

The rules apply the shared principles [code-principles.md](code-principles.md) (`C*`) to mobile code. The look of
screens is in `design-style.md`, if present; product and scope are in the project documents.

`MR*` are code rules, `MT*` are test rules. A number is stable: reviews and comments refer to it, new rules are
added at the end. The date next to a rule is the day of the user's decision.

**Mandatory**: a violation only with an exception in the report (reason, boundary). The rest are defaults, deviate
with an explanation.

---

## Simplicity

- **MR1. Smallest complete solution (mandatory).** A layer, interface or module appears when there is something to put
  in it. A use case that only calls one repository method is not needed.
- **MR2. Change boundaries.** A change does not go beyond the agreed scope. Code it made unnecessary is removed in it.

## Modules and dependencies

- **MR3. Modules by feature and layer.** A new feature gets `presentation`, and `domain` and `data` when there is
  something to put in them.

    ```text
    mobile/
      androidApp/, iosApp/     # entry points
      shared/                  # assembles the app: Koin, navigation, iOS framework
      core/domain/             # Result, errors, shared models
      core/data/               # shared HttpClient, no feature requests
      core/presentation/       # BaseScreenViewModel, BaseScreen
      core/designsystem/       # theme and shared components
      feature/<name>/{domain, data, presentation}/
      build-logic/             # shared module settings
    ```

    There are no `utils/`, `helpers/`, `common/`, `managers/` folders: code lives by subject (C16).
- **MR4. Dependency direction (mandatory).** `presentation → domain ← data`. A feature does not depend on another
  feature, `core` does not know about features, only `shared` assembles everything. A violation stops the build.
- **MR5. One file, one thing.** The file is named after its main type. A screen is `<Name>Screen.kt`, next to it
  `<Name>ViewModel.kt`, `<Name>UiState.kt` and `<Name>Action.kt`. Folders: MR60.
- **MR6. Contract: generated only (mandatory).** API types are generated from `openapi/@@prefix@@-api.json` and are not
  edited by hand. Do not invent endpoints and fields: if one is missing, describe the need and stop. An API type does
  not leave `data`: further on goes the model from `domain` (C14).

## Platforms

- **MR7. Shared code first (mandatory).** Code lives in `commonMain`. A platform capability is an interface in
  `commonMain` and implementations in `androidMain` and `iosMain`, both in one change; for one constant `expect val` is
  enough. Dependencies come through the constructor.
- **MR8. Entry points are thin.** `androidApp` and `iosApp` have no logic, layout or texts. Swift sees only
  `IosEntryPoint`. Everything another module does not need is `internal`.
- **MR9. State survives the system.** Rotation, backgrounding, process death and theme change do not lose what was
  typed. A draft goes into `SavedStateHandle` or `rememberSaveable`; secrets and amounts are not put there.

## Kotlin

- **MR10. An error is a value (mandatory).** An expected failure is `Result.Failure` with `DataError`, not an exception.

    ```kotlin
    repository
      .loadOrder(id)
      .onSuccess { updateUiState { copy(order = it) } }
      .onFailure { showSnackbar(it.toStringRes()) }
    ```

- **MR11. Money (mandatory).** An amount is a `Long` in minor units (kopiykas) named `…Minor`, together with the
  currency. `Double` and `Float` are forbidden for money, rates and quantities. The server computes final amounts.
- **MR12. Exact types.** Mutually exclusive states are a `sealed interface`, a set of values is an `enum`; `when` is
  exhaustive, without `else`. No `!!`, unsafe `as` or `Any`.
- **MR13. Names.** A function is a verb, a boolean is `is` / `has` / `can` / `should`. Exceptions: a Composable that
  draws is a noun in `PascalCase`; a callback is `on` + the action in the present tense (`onRetry`, `onDismiss`).
- **MR14. Size (mandatory).** A function is up to 40 lines, in tests up to 60, a class up to 500, nesting up to 2.
  The line limit does not apply to Composables and the navigation graph. The limit is deliberately softer than for C#
  (S11): the user's decision of 2026-12-28. A class is up to 500 lines (was 200), the number of functions in it is not
  limited. Decision of 2026-12-29.
- **MR15. Parameters (mandatory).** A function takes up to 4, a constructor up to 7. The limit does not apply to
  Composables and `data class`. More: a parameter model, and dependencies that work together go into one class. A
  boolean parameter that switches behavior means two functions (C4).
- **MR16. Immutability.** `val`, `data class`, `copy()`. `var` only in private state with one owner.
- **MR33. Function body (mandatory).** A function always has `{ }`, and the body starts on a new line, even when it
  is short. There is no `=` form either in code or in tests. An empty function is `{}`. Decision of 2026-12-29
  (replaces the decision of 2026-12-28 about `=` on one line).

    ```kotlin
    fun hasLoader(): Boolean {
      return contains<Overlay.ActionLoader>()
    }
    ```

- **MR34. Braces in `if` (mandatory).** The whole condition with its action on one line: no `{ }`:
  `if (isInitialized) return`. Longer: always with `{ }`, including every `else` branch. Decision of 2026-12-28.
- **MR35. Wrapping after `=`.** The value starts on the same line as `=`: `val errorRes = when (error) {`. On a new
  line only when the first line is longer than 120 characters. Decision of 2026-12-28.
- **MR36. Indentation (mandatory).** 2 spaces, no tabs: Compose has a lot of nesting. Decision of 2026-12-28.
- **MR37. Named arguments (mandatory).** With two or more arguments, at least one of them named, each argument is on
  its own line, with a comma after the last. A single argument stays on the line: `copy(order = order)`. A long call
  in an `if` condition goes first into a named `val`. Decision of 2026-12-28.

    ```kotlin
    Surface(
      modifier = modifier.fillMaxSize(),
      color = backgroundColor,
    ) {
      content()
    }
    ```

- **MR38. `when` branches (mandatory).** No blank lines between branches, even if a branch is long or has a comment.
  Decision of 2026-12-28.
- **MR39. Call chains (mandatory).** From three calls, each on a new line; one or two stay on the line if they fit.
  Only calls with `()` or `{ }` count, not fields. If at least one call is wrapped, all are wrapped.
  `Result.Success(1)` is one name, do not wrap at its dot.
  Decision of 2026-12-28.

    ```kotlin
    val authInfo = repository.observeAuthInfo().firstOrNull()

    return path
      .removePrefix(":feature:")
      .takeIf { path.startsWith(":feature:") }
      ?.substringBefore(':')
    ```

- **MR40. Class start (mandatory).** If the body of a class, interface or object has a variable or function, put a
  blank line after `{`. Without it: `enum`, a list of types only, like `sealed interface OrderAction`, and `companion object`.
  Decision of 2026-12-28, `companion object`: 2026-12-29.
- **MR41. Line before `return` (mandatory).** Two or more lines above in the same block: a blank line before `return`;
  one: no blank line. This does not apply to a one-line `if (…) return`. Decision of 2026-12-28.
- **MR42. Lines around blocks (mandatory).** A multi-line `if`, `when`, `for`, `while`, `try` or `launch` is separated
  by a blank line on both sides, except at the start and end of its `{ }`. This does not apply to a one-line `if` and
  Composable calls. Decision of 2026-12-28.
- **MR43. Parameters in a declaration (mandatory).** A function or class with one parameter stays on the line:
  `fun loadChat(id: String)`, `data class OnProductClick(val id: String)`. From two: each on its own line, with a comma
  after the last. Decision of 2026-12-28.
- **MR44. Visibility (mandatory).** `public` is not written: it is the default visibility. `explicitApi()` is off, so
  the compiler does not remind about `internal`: review checks MR8. Decision of 2026-12-28.
- **MR47. Repealed 2026-12-29.** It concerned `=` functions, which no longer exist (MR33); the compiler requires the
  return type.
- **MR49. Internal state (mandatory).** Mutable state that the class exposes read-only has the same name with an
  underscore: `_state` and `state` (MR19). An ordinary private field has no underscore. Decision of 2026-12-28.
- **MR50. Place of constants (mandatory).** Class constants are in a `private companion object`, and it is last in the
  class: fields are seen first. In a file without a class constants are private and also at the bottom. Decision of
  2026-12-29 (replaces the decision of 2026-12-28 about the class start).

    ```kotlin
    class ConnectivityObserver {

      private var isOnline = false

      private companion object {
        const val TIMEOUT_MILLIS = 5_000L
      }
    }
    ```

- **MR51. Constant names (mandatory).** `const val` is `UPPER_CASE`: `STOP_TIMEOUT_MILLIS`. An immutable value without
  `const` is named like an ordinary field: `emptyOrder`. Theme values are `PascalCase`: `@@Project@@Spacing.Regular`.
  Decision of 2026-12-28.
- **MR52. Unclear arguments (mandatory).** `true`, `false` and `null` are passed with a name:
  `@@Project@@Theme(isDarkMode = true)`. Exceptions: lambdas and Java functions, where there are no names, and writing
  the value itself (`parallel.set(true)`, `MutableStateFlow(null)`). For numbers a name is at your discretion.
  Decision of 2026-12-28.
- **MR53. Implementation name (mandatory).** A class implementing an interface is named after what makes it special:
  `OfflineFirstOrderRepository`, `KtorOrderRemoteDataSource`, `AndroidConnectivityObserver`. Nothing special:
  `AuthDataRepository`. `Impl` is not written; test fakes: MT4. Decision of 2026-12-28.
- **MR54. `it` in lambdas (mandatory).** `it` only when the whole lambda is on one line; a longer one names the
  parameter. Of nested lambdas only the deepest may have `it`. Decision of 2026-12-28.

    ```kotlin
    updateOverlays { current ->
      current.filterNot { it is Overlay.Snackbar }.toSet()
    }
    ```
- **MR55. Order in a class (mandatory).** Ordinary fields, flows (`StateFlow`, `SharedFlow`), public functions,
  `protected`, private, nested classes, `companion object` (MR50). A private flow and its public pair stand together,
  without a blank line; the comment goes above the pair. Decision of 2026-12-28, flows: 2026-12-29.

    ```kotlin
    private var isInitialized = false

    private val _state = MutableStateFlow(OrderUiState())
    val state: StateFlow<OrderUiState> = _state.asStateFlow()
    ```

## Coroutines

- **MR17. A coroutine has an owner (mandatory).** The `ViewModel` launches it in `viewModelScope`. `GlobalScope` and
  `runBlocking` are forbidden. `Dispatchers.*` comes through the constructor.
- **MR18. Cancellation (mandatory).** A new request for the same thing cancels the previous one: an old response does
  not overwrite a newer one. `CancellationException` is not swallowed.
- **MR19. Exposed state is read-only.** `StateFlow`, not `MutableStateFlow`: `_state.asStateFlow()`. In Compose:
  `collectAsStateWithLifecycle()`. `stateIn` or `shareIn` with `WhileSubscribed(5_000)` only when there is a flow
  before it that works on its own: database, server connection, geolocation. Without the timer it would work even when
  nobody listens. For a `MutableStateFlow` `stateIn` is redundant: there is nothing to stop. Decision of 2026-12-29.

    ```kotlin
    val messages = connector
      .observeMessages()
      .shareIn(scope, SharingStarted.WhileSubscribed(5_000))
    ```

## Screen

- **MR20. Network (mandatory).** `core/data` gives the app one configured `HttpClient`: gateway address, sign-in,
  timeout, turning errors into `DataError`. It has no feature requests. Each feature writes its own requests and
  repository in its `feature/<name>/data` and takes the client through Koin; it does not create its own `HttpClient`.
  Requests go only to the gateway. The screen does not know about Ktor, the `ViewModel` knows only the repository
  interface from `domain`. Clarified 2026-12-29.

    ```text
    core/data             HttpClient
    feature/order/domain  OrderRepository (interface)
    feature/order/data    KtorOrderRemoteDataSource (requests), OfflineFirstOrderRepository
    ```

- **MR64. Network errors: by response code (mandatory).** Decision of 2026-12-29.

    ```text
    core/domain/result       Result, Empty, Error, DataError.Remote, DataError.Local
    core/data/network        HttpClientFactory; apiSafeCall, platformApiSafeCall, handleHttpResponse; post, get, put, delete
    feature/<name>/data      repository: httpClient.post<XRequestDto, XDto>(…).map { it.toDomain() }
    core/presentation/mapper DataError.toStringRes()
    ```

    - Only `handleHttpResponse` turns a response code into `DataError.Remote`, only `platformApiSafeCall` turns
      exceptions into it. A repository has no `try` and does not check the status.
    - A repository returns `Result<…, DataError.Remote>` or `Empty<DataError.Remote>`. A feature does not create its
      own error types.
    - What a code means on this particular screen is decided by the `ViewModel`: `UNAUTHORIZED` on sign-in is
      «неправильний email або пароль». The rest is `else -> error.toStringRes()`. Write
      `when { error == … -> … }`, without a subject: `else` in a `when` over an `enum` stops detekt (MR12).
    - `platformApiSafeCall` is `expect` / `actual` (an exception to MR7): Android and iOS throw different exceptions,
      so each platform has its own full list of `catch`. A new exception is added to `.android.kt` and `.ios.kt`;
      `.jvm.kt` is a copy of Android for tests on a computer.
    - Names: parameter `httpClient`, repository `AuthDataRepository`.
    - An unexpected exception becomes `UNKNOWN`, and coroutine cancellation passes through (MR18).
    - The request log is `Logging` + `KermitLogger`, only in the Debug build (`AppConfig.isDebug`); passwords and
      cookies are hidden (MR28).

    ```kotlin
    override suspend fun signIn(
      email: String,
      password: String,
    ): Empty<DataError.Remote> {
      return httpClient.post(
        route = "/api/auth/login",
        request = LoginRequestDto(email, password),
      )
    }
    ```

- **MR21. One state and one input for actions (mandatory).** The `ViewModel` inherits `BaseScreenViewModel` and exposes
  one `state`. Screen actions are described by `sealed interface <Name>Action`, one function `onAction` receives them.
  A `when` branch only calls a private function named after the intent, it has no logic; no `else` (MR12). A one-off
  event (navigation, scrolling, message) is a state field `Event<T>?` named `…Event`, not a `Channel`: `Event` fires
  once. The screen performs it through `HandleEvent`, not while drawing (MR26). What goes over the screen (indicator,
  blocking, snackbar) is an `Overlay` variant; a new look is a new variant, not a flag in the feature state. An
  indicator inside the content is, on the contrary, a feature state field (MR56).

    ```kotlin
    internal sealed interface OrderAction {
      data class OnProductClick(val id: String) : OrderAction
      data object OnConfirmOrderClick : OrderAction
    }

    fun onAction(action: OrderAction) {
      when (action) {
        is OrderAction.OnProductClick -> selectProduct(action.id)
        OrderAction.OnConfirmOrderClick -> confirmOrder()
      }
    }

    // ViewModel
    updateUiState { copy(orderConfirmedEvent = Event(Unit)) }
    // screen
    HandleEvent(state.uiState.orderConfirmedEvent) { openNextOrder() }
    ```

- **MR60. Folders in a module (mandatory).** A module's files do not lie in one heap: the package equals the folder,
  and a folder appears together with its first file (MR1). Tests are in the same folders. Decision of 2026-12-29.

    ```text
    feature/<name>/presentation/
      di/                  # <Name>Module.kt
      screen/<screen>/     # Screen, ViewModel, UiState, Action and what only this screen needs
        component/         # parts of this screen
      component/           # parts shared by several screens of the feature
      model/               # display models <Name>Ui
      mapper/              # domain → display model
      navigation/          # routes

    feature/<name>/domain/
      model/               # feature models, no suffix
      repository/          # repository interfaces
      validator/           # input validation
      interactor/          # use case (MR1)

    feature/<name>/data/
      di/
      repository/          # repository implementations
      datasource/remote/, datasource/local/   # when a repository has several sources
      model/               # API types: <Name>Dto
      mapper/              # Dto or Entity ↔ domain
      database/entity/, database/dao/         # <Name>Entity, <Name>Dao
    ```

    A nested screen is a nested folder: `screen/register/success/`. `core` modules have the same folder names, and what
    features do not have lives by subject: `core/data`: `network/` and `session/`, `core/domain`: `result/`,
    `core/presentation`: `event/` and `screen/`, `core/designsystem`: `component/<name>/` and `theme/`.

- **MR63. Suffix by layer (mandatory).** The name shows where the model comes from. Decision of 2026-12-29.

    | Model | Name | Where |
    | --- | --- | --- |
    | API request or response body | `ProductDto`, `LoginRequestDto` | `data/model/` |
    | database table on the phone | `ProductEntity` | `data/database/entity/` |
    | domain | `Product` | `domain/model/` |
    | display | `ProductUi` | `presentation/model/` |

    The generator adds `Dto` (MR6): `LoginRequest` from the contract becomes `LoginRequestDto`. `Dto` and `Entity` do
    not leave `data`. Conversions are extension functions in `mapper/`: `toDomain()`, `toDto()`, `toEntity()`, `toUi()`.

- **MR61. `UiState` is data only (mandatory).** It is a `data class` with values ready to show: text, visibility,
  button availability, `…Ui` models, `Event` events. The `ViewModel` makes decisions. Decision of 2026-12-29.

    | Allowed in `UiState` | Not allowed in `UiState` → where it lives |
    | --- | --- |
    | default values | deciding what an error or server response means → `ViewModel` |
    | a short query function about its own fields: `isEmpty()`, `hasLoader()` | functions that change state: `showFailure()`, `reveal()` → `ViewModel`, `updateUiState { copy(…) }` |
    | `toString()` that hides typed input (MR28) | creating an `Event` → `ViewModel` |
    | | errors and `domain` models from which the screen itself makes text → `mapper/` |
    | | data the screen does not show: an address for a repeat request → private `ViewModel` field |

    ```kotlin
    // no: the state decides what to show itself
    fun showFailure(error: DataError): LoginUiState { … }

    // yes: the ViewModel decides, the state stores
    updateUiState { copy(notice = LoginNoticeUi(errorRes)) }
    ```

- **MR62. Display models (mandatory).** What a part of the screen draws is `data class <Name>Ui` in `model/`, one type
  per file, without logic. The conversion is an extension function `toUi()` in `mapper/<Name>Mapper.kt`: it formats,
  chooses text and icon, makes no requests. A Composable receives a ready model and has no `when` over a `domain`
  model. Text without arguments is a `StringResource`, with an argument or from several variants a `TextProvider`. A
  simple field needs no separate model (MR1). Decision of 2026-12-29.
- **MR22. All states (mandatory).** A screen has loading, data, empty, error and "no network". While a write is in
  progress the button is disabled. After a disconnect the app does not repeat the write itself but re-reads the data.
- **MR56. Loading by situation (mandatory).** The person sees what exactly is waiting, and "back" always works: the top
  bar is outside the indicator. Decision of 2026-12-29.

    | Situation | What is visible | In code |
    | --- | --- | --- |
    | First opening of a screen | bar and spinner; no content yet | `loadScreen` → `Overlay.ScreenLoader` |
    | An action that must be waited for: save, delete | content is blocked and hidden under a translucent screen color, so the boundary with the bar is not visible; on top a spinner in a primary-color square | `runAction` → `Overlay.ActionLoader` |
    | Search, filter, list pagination | indicator in the list itself, the screen is not blocked | `isLoading` field in the feature `uiState`, no `Overlay` |

    `loadScreen` only while there is no content yet: it removes the content from the screen.

- **MR59. Screen error (mandatory).** The request in `loadScreen` and `runAction` returns a `Result`, and
  `BaseScreenViewModel` shows the error. Decision of 2026-12-29.

    | What failed | What is visible | Different behavior on one screen |
    | --- | --- | --- |
    | `loadScreen` | full-screen error and «Спробувати ще раз»; the top bar works | `override fun showScreenError` |
    | `runAction` | `Snackbar`; content and typed input stay | `override fun showActionError` |

    A screen has one `loadScreen`: «Спробувати ще раз» repeats the last one. Several requests are combined in it into
    one `Result`. Values for the request are read inside `{ }`, otherwise a retry takes the old ones. An optional part
    of the screen loads separately, with its own `isLoading`. A different error look is the `errorContent` parameter
    of `BaseScreen`.

    `onRetryClick` is a base class function, not an action in `<Name>Action`: the only exception to MR21. A screen may
    override it; the ordinary retry is then `super.onRetryClick()`. A new `loadScreen` cancels the previous one;
    a second `runAction` does not start while the first is running.

- **MR58. Screen start (mandatory).** `getInitialUiState()` returns the initial state: it answers immediately, without
  requests. Data is loaded by `onInitialize()`, which fires once when the screen is opened. `init { }` in a `ViewModel`
  is not written for this. Decision of 2026-12-29.

    ```kotlin
    override fun getInitialUiState(): ProductUiState {
      return ProductUiState()
    }

    override fun onInitialize() {
      loadScreen { loadProduct() }
    }
    ```

- **MR57. Top bar (mandatory).** A screen passes `@@Project@@TopBar` to the `topBar` parameter of `BaseScreen` and does
  not draw the bar in `ScreenContent`. The look is what the platform is used to: Android: arrow and title on the left,
  iOS: chevron and title in the middle. The root screen has no arrow. Decision of 2026-12-29.
- **MR23. An old version lives long (mandatory).** An unknown field is ignored, an unknown enum value does not crash
  the screen.

## Compose

- **MR24. Texts from resources only (mandatory).** The project supplement names the languages; without an entry:
  Ukrainian (`composeResources/values/`) and English (`values-en/`). Each language has the same keys. Sentences are not
  glued from parts, plurals are `plurals`. Terms are as on the web, if there is one.
- **MR25. `Screen` and `ScreenContent` (mandatory).** `OrderScreen` takes the `ViewModel`, subscribes to the state,
  performs events and calls `BaseScreen` with `baseUiState`. `OrderScreenContent` only draws: it gets `uiState` and
  `onAction`, without Koin, `ViewModel` or navigation. `BaseScreen` does not know the feature state, so it has no
  generics. A Composable that draws has a parameter `modifier: Modifier = Modifier`.

    The `ViewModel` is a screen parameter with a default value, not a variable in the body:
    `viewModel: OrderViewModel = koinViewModel()`. Decision of 2026-12-29.

    ```kotlin
    BaseScreen(
      baseUiState = state.baseUiState,
      onRetryClick = viewModel::onRetryClick,
      topBar = { @@Project@@TopBar(title = stringResource(Res.string.order)) },
    ) {
      OrderScreenContent(
        uiState = state.uiState,
        onAction = viewModel::onAction,
      )
    }
    ```

- **MR26. Pure composition (mandatory).** No side effects while drawing: a user action goes in a handler, the rest in
  an effect with full keys. `LazyColumn` has stable `key`s.
- **MR27. Theme only (mandatory).** `Color(…)`, color names, `.dp` and `.sp` only in `core/designsystem`. Spacing from
  `@@Project@@Spacing`, fonts and colors from `MaterialTheme`. A size that is not spacing gets a name in the theme.
  Colors are the same as on the web, if there is one.

    ```kotlin
    Spacer(Modifier.height(20.dp))                  // no
    Spacer(Modifier.height(@@Project@@Spacing.Regular))  // yes
    ```
- **MR45. Composable parameter order (mandatory).** First parameters without default values, then `modifier`, then the
  other optional ones, `content` last. Decision of 2026-12-28.
- **MR46. Action names (mandatory).** An action names what happened on the screen: `On` + subject + event
  (`OnRetryClick`, `OnMenuDismiss`, `OnImagePicked`). The private function it calls is named after the intent
  (`retry`). Decision of 2026-12-28.
- **MR48. Previews (mandatory).** Every `ScreenContent` and every shared component has two private previews at the
  bottom of the file, `LightPreview` and `DarkPreview`. Their data is made up. Decision of 2026-12-28.

    ```kotlin
    @Preview
    @Composable
    private fun DarkPreview() {
      Themed(isDarkMode = true)
    }

    @Composable
    private fun Themed(isDarkMode: Boolean) {
      @@Project@@Theme(isDarkMode = isDarkMode) {
        Surface { OrderScreenContent() }
      }
    }
    ```

## Security, accessibility, dependencies

- **MR28. Nothing extra on the device (mandatory).** No secrets in code and resources: the app can be taken apart. The
  encryption key only in Keystore / Keychain, the session itself encrypted in DataStore. The Release build writes
  nothing to the log; Debug writes requests and responses, but never passwords, cookies or tokens.
- **MR29. Accessibility (mandatory).** A touch target is at least 48 dp, an icon button has a description, the screen
  is usable at 200 % font size.
- **MR30. Dependencies (mandatory).** A new library or system permission needs the user's approval and must support
  Android **and** iOS. Navigation is Navigation 3, with the second screen.
- **MR31. Checks are not bypassed (mandatory).** `@Suppress`, baseline files and loosening configuration to pass a
  check are forbidden. `./gradlew ktlintFormat` formats.
- **MR32. Comments.** In English and only "why" (C10): a non-obvious decision, a limitation or a trap. No "what this
  is" descriptions, including KDoc on classes and functions. Decision of 2026-12-28. Exception: base classes in `core`:
  a short KDoc says when to use what. Decision of 2026-12-29. Old Ukrainian comments are translated only when the code
  next to them changes.
  A comment is understandable to someone seeing the file for the first time: short sentences, ordinary words, one
  thought, and it says what will break without this line. Decision of 2026-12-29.

    One look for all code: above a class, function or field `/** */`, inside a function `//`. A comment line is up to
    80 characters, then a new line. Decision of 2026-12-29.

    ```kotlin
    /**
     * Without `lazy` the state would be created before the screen gets its
     * repository, and the app could crash.
     */
    private val _state by lazy { … }

    override fun onInitialize() {
      // Briefly, why exactly this way.
      loadScreen { loadProduct() }
    }
    ```

## Tests

- **MT1. Shared tests (mandatory).** New behavior and fixes have a test in `commonTest`: it runs on the JVM in seconds
  and on the iOS simulator. The `jvm()` target exists only for this.
- **MT2. What to test.** `ViewModel`: state changes, `data`: responses and errors, `domain`: boundary values, screen: what
  the person sees and taps.
- **MT3. Names.** In English, a sentence about behavior: `` fun `stops loading when the request is cancelled`() ``.
- **MT4. Own fakes.** Simple classes named `…Fake` (`AuthRepositoryFake`) next to the test, without mocking libraries.
  `ktor-client-mock` supplies server responses. No live server and no real data.
- **MT5. No randomness.** `runTest` and controlled time; no `delay` for the sake of waiting.
- **MT6. Scenarios.** Error, empty, no network, late response, double tap. For a defect: a test that reproduces it.
- **MT7. Honesty (mandatory).** A red test is not disabled or weakened.
- **MT8.** Arrange, act and assert are separate blocks.

## Who checks

Everything a machine can check, the machine checks; the rest is review. The Gradle settings themselves live in the
project's `mobile/`: the core does not contain them. What the project has not yet connected, review checks.

| By what | Rules | Where it does not apply |
| --- | --- | --- |
| Gradle build | MR4 | |
| Compiler (warnings are errors) | part of MR12 | |
| ktlint | format in MR31, MR34, MR36, MR38, MR43, `const` in MR51 | |
| detekt | MR13, MR14, MR17, MR25, MR26, MR45, `Impl` in MR53, long lambdas in MR54 | |
| detekt with type analysis | MR12, MR15, MR16 (`data class`), `Dispatchers` in MR17, `runCatching` in MR18 | iOS-only code and `androidApp` |
| Android Lint | manifest, Android resources | |
| Own detekt rules (`mobile/detekt-rules`) | MR3, MR11, MR24, MR27, comment look in MR32, MR33, MR35, MR37, MR39–MR42, MR44, MR46, MR48–MR50, MR55 | |
| Own rules with type analysis | MR52 | iOS-only code, `androidApp` and `build-logic` |
| `projectFilesCheck` | identical translation keys in MR24, ban on `@Suppress` and baseline in MR31 | |
| Review | the rest | |
