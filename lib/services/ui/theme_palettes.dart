part of 'theme_service.dart';

// Both modes share one swatch order. Week preferences store the index into
// this list, so adjust each pair together and keep existing slots in place.
const _themeColors = <AppTheme, _Palette>{
  AppTheme.tabulr: (
    dark: _ThemeColors(
      background: Color(0xFF0C1020),
      surface: Color(0xFF141B2E),
      onSurface: Color(0xFFF0F4FF),
      primary: Color(0xFFA5B7FF),
      degree: Color(0xFFBE9CFE),
      calendar: Color(0xFF81D5F6),
      explore: Color(0xFFFFCC71),
      error: Color(0xFFFF7777),
    ),
    light: _ThemeColors(
      background: Color(0xFFF1F4FD),
      surface: Color(0xFFFFFFFF),
      onSurface: Color(0xFF141E36),
      primary: Color(0xFF243DD5),
      degree: Color(0xFF783FAE),
      calendar: Color(0xFF0C6C87),
      explore: Color(0xFF895A00),
      error: Color(0xFFDA3633),
    ),
    courses: [
      (light: Color(0xFF3965D6), dark: Color(0xFF5B86EF)),
      (light: Color(0xFF015B7A), dark: Color(0xFF65D6FF)),
      (light: Color(0xFF80580D), dark: Color(0xFFFFCC72)),
      (light: Color(0xFF5B2A9A), dark: Color(0xFFC396FF)),
      (light: Color(0xFF068557), dark: Color(0xFF3ACB95)),
      (light: Color(0xFF9B1B61), dark: Color(0xFFDD63A4)),
      (light: Color(0xFF144CA8), dark: Color(0xFF6FA1F3)),
      (light: Color(0xFFA74C11), dark: Color(0xFFF39D67)),
      (light: Color(0xFF863CA6), dark: Color(0xFFC078DE)),
      (light: Color(0xFF1F6702), dark: Color(0xFF98D87F)),
    ],
  ),
  AppTheme.githubDark: (
    dark: _ThemeColors(
      background: Color(0xFF0D1117),
      surface: Color(0xFF161B22),
      onSurface: Color(0xFFE6EDF3),
      primary: Color(0xFF56D364),
      degree: Color(0xFF79B8FF),
      calendar: Color(0xFFE3B341),
      explore: Color(0xFFC9A0FF),
      error: Color(0xFFFF6B6B),
    ),
    light: _ThemeColors(
      background: Color(0xFFF0F3F6),
      surface: Color(0xFFFFFFFF),
      onSurface: Color(0xFF1F2328),
      primary: Color(0xFF167337),
      degree: Color(0xFF0961C5),
      calendar: Color(0xFF895600),
      explore: Color(0xFF803FBD),
      error: Color(0xFFDA3633),
    ),
    courses: [
      (light: Color(0xFF00881A), dark: Color(0xFF5DD575)),
      (light: Color(0xFF1365C4), dark: Color(0xFF53A0FC)),
      (light: Color(0xFF745100), dark: Color(0xFFEDAF1B)),
      (light: Color(0xFF5D338E), dark: Color(0xFFD2AEFF)),
      (light: Color(0xFF014D48), dark: Color(0xFF1CA9A0)),
      (light: Color(0xFFB23176), dark: Color(0xFFFC6FB9)),
      (light: Color(0xFF0A681B), dark: Color(0xFF8FE99E)),
      (light: Color(0xFFA05019), dark: Color(0xFFFFAB74)),
      (light: Color(0xFF6548C4), dark: Color(0xFFA085FF)),
      (light: Color(0xFF10668A), dark: Color(0xFF74D4FF)),
    ],
  ),
  AppTheme.draculaDark: (
    dark: _ThemeColors(
      background: Color(0xFF211B32),
      surface: Color(0xFF302840),
      onSurface: Color(0xFFF8F5FF),
      primary: Color(0xFFBD93F9),
      degree: Color(0xFF50FA9C),
      calendar: Color(0xFFFFB86C),
      explore: Color(0xFFFF79C6),
      error: Color(0xFFFF5555),
    ),
    light: _ThemeColors(
      background: Color(0xFFEAE1FF),
      surface: Color(0xFFFBF8FF),
      onSurface: Color(0xFF302440),
      primary: Color(0xFF712BD4),
      degree: Color(0xFF047048),
      calendar: Color(0xFF91480D),
      explore: Color(0xFFB20D76),
      error: Color(0xFFFF5555),
    ),
    courses: [
      (light: Color(0xFF633FA7), dark: Color(0xFFB491FB)),
      (light: Color(0xFF005C28), dark: Color(0xFF52FA9C)),
      (light: Color(0xFFA11560), dark: Color(0xFFFF71BC)),
      (light: Color(0xFF522B00), dark: Color(0xFFF9AE60)),
      (light: Color(0xFF067990), dark: Color(0xFF7AE7FF)),
      (light: Color(0xFF757600), dark: Color(0xFFF4F655)),
      (light: Color(0xFF484ECE), dark: Color(0xFF8289FA)),
      (light: Color(0xFF752778), dark: Color(0xFFF0A1F3)),
      (light: Color(0xFF046763), dark: Color(0xFF56D1CB)),
      (light: Color(0xFF933125), dark: Color(0xFFFD9587)),
    ],
  ),
  AppTheme.nordDark: (
    dark: _ThemeColors(
      background: Color(0xFF242D3E),
      surface: Color(0xFF343F54),
      onSurface: Color(0xFFECEFF4),
      primary: Color(0xFF94C4E7),
      degree: Color(0xFFC9A7CD),
      calendar: Color(0xFFA3CEB4),
      explore: Color(0xFFEBCB8B),
      error: Color(0xFFBF616A),
    ),
    light: _ThemeColors(
      background: Color(0xFFDDE6F0),
      surface: Color(0xFFF4F8FC),
      onSurface: Color(0xFF2A3647),
      primary: Color(0xFF365E81),
      degree: Color(0xFF794F79),
      calendar: Color(0xFF276854),
      explore: Color(0xFF805710),
      error: Color(0xFFBF616A),
    ),
    courses: [
      (light: Color(0xFF044B75), dark: Color(0xFF4FB8F8)),
      (light: Color(0xFF582047), dark: Color(0xFFEF88D0)),
      (light: Color(0xFF2E4E12), dark: Color(0xFF9DB987)),
      (light: Color(0xFF856119), dark: Color(0xFFF9D591)),
      (light: Color(0xFF0C7C7C), dark: Color(0xFF8AFFFF)),
      (light: Color(0xFF685CAE), dark: Color(0xFFD1C9FF)),
      (light: Color(0xFF216271), dark: Color(0xFF92D6E7)),
      (light: Color(0xFF7C3D23), dark: Color(0xFFFCB091)),
      (light: Color(0xFF704B6B), dark: Color(0xFFEAABE1)),
      (light: Color(0xFF1B6D42), dark: Color(0xFF83D6A9)),
    ],
  ),
  AppTheme.tokyoNightDark: (
    dark: _ThemeColors(
      background: Color(0xFF101126),
      surface: Color(0xFF1C1F3E),
      onSurface: Color(0xFFD4DBFF),
      primary: Color(0xFF749CFF),
      degree: Color(0xFFFF88D3),
      calendar: Color(0xFF52E4E0),
      explore: Color(0xFFC39CFF),
      error: Color(0xFFF7768E),
    ),
    light: _ThemeColors(
      background: Color(0xFFE2E6FF),
      surface: Color(0xFFF6F6FF),
      onSurface: Color(0xFF202554),
      primary: Color(0xFF005AC8),
      degree: Color(0xFFB51275),
      calendar: Color(0xFF007175),
      explore: Color(0xFF7520C2),
      error: Color(0xFFCC517A),
    ),
    courses: [
      (light: Color(0xFF164799), dark: Color(0xFF609AFB)),
      (light: Color(0xFF921065), dark: Color(0xFFFC6BC9)),
      (light: Color(0xFF077D7A), dark: Color(0xFF57E6E1)),
      (light: Color(0xFF7C54B4), dark: Color(0xFFCEACFF)),
      (light: Color(0xFF995F18), dark: Color(0xFFFFC076)),
      (light: Color(0xFF2E5600), dark: Color(0xFF88B655)),
      (light: Color(0xFF4B4ABF), dark: Color(0xFF7D7CF2)),
      (light: Color(0xFF6E501B), dark: Color(0xFFFFDEA7)),
      (light: Color(0xFF702A94), dark: Color(0xFFC583E9)),
      (light: Color(0xFF196795), dark: Color(0xFF7BCCFE)),
    ],
  ),
  AppTheme.gruvboxDark: (
    dark: _ThemeColors(
      background: Color(0xFF211D19),
      surface: Color(0xFF332C24),
      onSurface: Color(0xFFF2E5BC),
      primary: Color(0xFFFABD2F),
      degree: Color(0xFFB8BB26),
      calendar: Color(0xFF83C1A8),
      explore: Color(0xFFFE915D),
      error: Color(0xFFCC241D),
    ),
    light: _ThemeColors(
      background: Color(0xFFF1DFAD),
      surface: Color(0xFFFFF4CE),
      onSurface: Color(0xFF3C3023),
      primary: Color(0xFF86520A),
      degree: Color(0xFF62620B),
      calendar: Color(0xFF006659),
      explore: Color(0xFF9C401A),
      error: Color(0xFF9D0006),
    ),
    courses: [
      (light: Color(0xFF8F6800), dark: Color(0xFFFFD45D)),
      (light: Color(0xFF464D00), dark: Color(0xFFA5B113)),
      (light: Color(0xFF007D68), dark: Color(0xFF7ED0C1)),
      (light: Color(0xFF561500), dark: Color(0xFFFF9A78)),
      (light: Color(0xFF7D2F5C), dark: Color(0xFFD675AD)),
      (light: Color(0xFF255284), dark: Color(0xFF6B9FD8)),
      (light: Color(0xFF675E19), dark: Color(0xFFD2C76B)),
      (light: Color(0xFF89517B), dark: Color(0xFFDE9ECD)),
      (light: Color(0xFF246D0D), dark: Color(0xFF74AE62)),
      (light: Color(0xFF423A6B), dark: Color(0xFFABA4D9)),
    ],
  ),
  AppTheme.catppuccinDark: (
    dark: _ThemeColors(
      background: Color(0xFF211F32),
      surface: Color(0xFF332F48),
      onSurface: Color(0xFFF2E6FC),
      primary: Color(0xFFFAB387),
      degree: Color(0xFFCBA6F7),
      calendar: Color(0xFFA6E3A1),
      explore: Color(0xFF89DCEB),
      error: Color(0xFFF38BA8),
    ),
    light: _ThemeColors(
      background: Color(0xFFF5E8F2),
      surface: Color(0xFFFFF9FC),
      onSurface: Color(0xFF4C405A),
      primary: Color(0xFF89441D),
      degree: Color(0xFF8244A3),
      calendar: Color(0xFF377042),
      explore: Color(0xFF006C85),
      error: Color(0xFFD20F39),
    ),
    courses: [
      (light: Color(0xFF7A3B13), dark: Color(0xFFF4AB7F)),
      (light: Color(0xFF572B7D), dark: Color(0xFFD6A7FF)),
      (light: Color(0xFF377832), dark: Color(0xFFACECA7)),
      (light: Color(0xFF075257), dark: Color(0xFF7DBFC3)),
      (light: Color(0xFF98517D), dark: Color(0xFFFFDAF0)),
      (light: Color(0xFF3C65B3), dark: Color(0xFF6699FC)),
      (light: Color(0xFF6E581D), dark: Color(0xFFFCE6B1)),
      (light: Color(0xFF1F6F64), dark: Color(0xFF95E1D5)),
      (light: Color(0xFF444F87), dark: Color(0xFFB2BFFA)),
      (light: Color(0xFF8A584F), dark: Color(0xFFF8C2B8)),
    ],
  ),
  AppTheme.solarizedDark: (
    dark: _ThemeColors(
      background: Color(0xFF00212B),
      surface: Color(0xFF063642),
      onSurface: Color(0xFFFDF6E3),
      primary: Color(0xFF41C2AE),
      degree: Color(0xFFE6AF29),
      calendar: Color(0xFF66B4ED),
      explore: Color(0xFFAEAAFD),
      error: Color(0xFFDC322F),
    ),
    light: _ThemeColors(
      background: Color(0xFFEEE6CD),
      surface: Color(0xFFFDF6E3),
      onSurface: Color(0xFF073642),
      primary: Color(0xFF006D65),
      degree: Color(0xFF845B00),
      calendar: Color(0xFF1468A1),
      explore: Color(0xFF5D55A1),
      error: Color(0xFFDC322F),
    ),
    courses: [
      (light: Color(0xFF047E6E), dark: Color(0xFF23B09D)),
      (light: Color(0xFF966700), dark: Color(0xFFE3A215)),
      (light: Color(0xFF016ABE), dark: Color(0xFF359FF5)),
      (light: Color(0xFF463785), dark: Color(0xFFBDAFFF)),
      (light: Color(0xFF425200), dark: Color(0xFFC7E159)),
      (light: Color(0xFF921958), dark: Color(0xFFFD7CBE)),
      (light: Color(0xFF14607C), dark: Color(0xFF78D4F8)),
      (light: Color(0xFF0C6F2F), dark: Color(0xFF6EC98D)),
      (light: Color(0xFF993F09), dark: Color(0xFFFD985E)),
      (light: Color(0xFF384FA6), dark: Color(0xFF899FEE)),
    ],
  ),
  AppTheme.arcticFrost: (
    dark: _ThemeColors(
      background: Color(0xFF051925),
      surface: Color(0xFF0B303E),
      onSurface: Color(0xFFE3FAFF),
      primary: Color(0xFF60E8FC),
      degree: Color(0xFF9AAFFF),
      calendar: Color(0xFFFBAAD9),
      explore: Color(0xFF87F2CA),
      error: Color(0xFFFF8A94),
    ),
    light: _ThemeColors(
      background: Color(0xFFD5F2F8),
      surface: Color(0xFFF3FDFF),
      onSurface: Color(0xFF103447),
      primary: Color(0xFF006F7D),
      degree: Color(0xFF5345BA),
      calendar: Color(0xFFA63870),
      explore: Color(0xFF006754),
      error: Color(0xFFC93F4C),
    ),
    courses: [
      (light: Color(0xFF067F86), dark: Color(0xFF79F7FF)),
      (light: Color(0xFF465ABC), dark: Color(0xFF8195F5)),
      (light: Color(0xFF84366C), dark: Color(0xFFDD82C1)),
      (light: Color(0xFF025736), dark: Color(0xFF5CCEA0)),
      (light: Color(0xFF876122), dark: Color(0xFFFFD798)),
      (light: Color(0xFF362F77), dark: Color(0xFFC6C1FF)),
      (light: Color(0xFF104C6F), dark: Color(0xFF87D1FF)),
      (light: Color(0xFF673D8E), dark: Color(0xFFCDA1F7)),
      (light: Color(0xFF446F00), dark: Color(0xFFB4DE75)),
      (light: Color(0xFF026576), dark: Color(0xFF49C1D8)),
    ],
  ),
  AppTheme.amoledDark: (
    dark: _ThemeColors(
      background: Color(0xFF000000),
      surface: Color(0xFF111111),
      onSurface: Color(0xFFFAFAFA),
      primary: Color(0xFFFFFFFF),
      degree: Color(0xFFB4C8DE),
      calendar: Color(0xFFDBD5BC),
      explore: Color(0xFFD6C5E4),
      error: Color(0xFFFF6B6B),
    ),
    light: _ThemeColors(
      background: Color(0xFFE9E9E9),
      surface: Color(0xFFFFFFFF),
      onSurface: Color(0xFF101010),
      primary: Color(0xFF111111),
      degree: Color(0xFF384C67),
      calendar: Color(0xFF655634),
      explore: Color(0xFF5B4265),
      error: Color(0xFFDC2626),
    ),
    courses: [
      (light: Color(0xFF2E4D7F), dark: Color(0xFFCADEFF)),
      (light: Color(0xFF084827), dark: Color(0xFF8DFFC3)),
      (light: Color(0xFF795B16), dark: Color(0xFFEECC83)),
      (light: Color(0xFF7F59B3), dark: Color(0xFFC9A2FF)),
      (light: Color(0xFF7C2C53), dark: Color(0xFFBE7C9B)),
      (light: Color(0xFF0D8289), dark: Color(0xFF61BDC4)),
      (light: Color(0xFF4B571F), dark: Color(0xFFB6C290)),
      (light: Color(0xFF586997), dark: Color(0xFFA9BBEA)),
      (light: Color(0xFF6E3D19), dark: Color(0xFFE5AB83)),
      (light: Color(0xFF624F78), dark: Color(0xFFB09EC7)),
    ],
  ),
  AppTheme.sunset: (
    dark: _ThemeColors(
      background: Color(0xFF29132A),
      surface: Color(0xFF432039),
      onSurface: Color(0xFFFFE9DC),
      primary: Color(0xFFFF9455),
      degree: Color(0xFFFF84AE),
      calendar: Color(0xFFFFDC71),
      explore: Color(0xFFCBA6FF),
      error: Color(0xFFFF5C75),
    ),
    light: _ThemeColors(
      background: Color(0xFFFFE1CC),
      surface: Color(0xFFFFF6EB),
      onSurface: Color(0xFF492233),
      primary: Color(0xFFB03D0C),
      degree: Color(0xFFAD1E62),
      calendar: Color(0xFF835200),
      explore: Color(0xFF7640A6),
      error: Color(0xFFC4233F),
    ),
    courses: [
      (light: Color(0xFFB25011), dark: Color(0xFFFF924E)),
      (light: Color(0xFF8E1E51), dark: Color(0xFFFF7EB8)),
      (light: Color(0xFF5F4A00), dark: Color(0xFFFFDD6F)),
      (light: Color(0xFF7955B0), dark: Color(0xFFD4BAFF)),
      (light: Color(0xFF197B6A), dark: Color(0xFF82E6D3)),
      (light: Color(0xFF1E4291), dark: Color(0xFF759DF1)),
      (light: Color(0xFFA61B8A), dark: Color(0xFFE76BCE)),
      (light: Color(0xFF864510), dark: Color(0xFFFFBC88)),
      (light: Color(0xFF77208A), dark: Color(0xFFEA96FC)),
      (light: Color(0xFF72690D), dark: Color(0xFFD2C970)),
    ],
  ),
  AppTheme.forest: (
    dark: _ThemeColors(
      background: Color(0xFF061F18),
      surface: Color(0xFF11372B),
      onSurface: Color(0xFFE8F8EB),
      primary: Color(0xFF60E6A0),
      degree: Color(0xFFF6BE65),
      calendar: Color(0xFF78CDE0),
      explore: Color(0xFFC8E783),
      error: Color(0xFFFF7B72),
    ),
    light: _ThemeColors(
      background: Color(0xFFD8EFDF),
      surface: Color(0xFFF4FFF6),
      onSurface: Color(0xFF123E2C),
      primary: Color(0xFF00623D),
      degree: Color(0xFF905509),
      calendar: Color(0xFF11647A),
      explore: Color(0xFF51700D),
      error: Color(0xFFC4302B),
    ),
    courses: [
      (light: Color(0xFF158454), dark: Color(0xFF44ECA2)),
      (light: Color(0xFF9B6300), dark: Color(0xFFF8BD59)),
      (light: Color(0xFF015D79), dark: Color(0xFF78CCE7)),
      (light: Color(0xFF364E00), dark: Color(0xFFE0FF9A)),
      (light: Color(0xFF6E46AD), dark: Color(0xFFB087F4)),
      (light: Color(0xFF88324A), dark: Color(0xFFE49CAF)),
      (light: Color(0xFF0F6829), dark: Color(0xFF73B485)),
      (light: Color(0xFF016F62), dark: Color(0xFF63E2D1)),
      (light: Color(0xFF6D5320), dark: Color(0xFFD1B582)),
      (light: Color(0xFF264583), dark: Color(0xFF86A5E0)),
    ],
  ),
  AppTheme.rosePine: (
    dark: _ThemeColors(
      background: Color(0xFF211A28),
      surface: Color(0xFF342737),
      onSurface: Color(0xFFF5E3EE),
      primary: Color(0xFFF4ABB4),
      degree: Color(0xFF9CCFD8),
      calendar: Color(0xFFC4A7E7),
      explore: Color(0xFFF6C177),
      error: Color(0xFFEB6F92),
    ),
    light: _ThemeColors(
      background: Color(0xFFF5DEDE),
      surface: Color(0xFFFFF6F3),
      onSurface: Color(0xFF49344E),
      primary: Color(0xFF9F3E5C),
      degree: Color(0xFF306B77),
      calendar: Color(0xFF774D91),
      explore: Color(0xFF885612),
      error: Color(0xFFB4637A),
    ),
    courses: [
      (light: Color(0xFF602127), dark: Color(0xFFFF9EA5)),
      (light: Color(0xFF307A87), dark: Color(0xFF90CEDA)),
      (light: Color(0xFF6F4D9D), dark: Color(0xFFC59EFC)),
      (light: Color(0xFF906713), dark: Color(0xFFFFC553)),
      (light: Color(0xFF104370), dark: Color(0xFF6698C7)),
      (light: Color(0xFF295C23), dark: Color(0xFFCEFBC9)),
      (light: Color(0xFF85386B), dark: Color(0xFFE395C8)),
      (light: Color(0xFF533E76), dark: Color(0xFFD7C1FF)),
      (light: Color(0xFF0A4C3D), dark: Color(0xFF62CAB1)),
      (light: Color(0xFF864123), dark: Color(0xFFDE9A7E)),
    ],
  ),
  AppTheme.oneDark: (
    dark: _ThemeColors(
      background: Color(0xFF1C2027),
      surface: Color(0xFF282F39),
      onSurface: Color(0xFFDDE0E8),
      primary: Color(0xFFD77BEE),
      degree: Color(0xFF61AFEF),
      calendar: Color(0xFFE5C07B),
      explore: Color(0xFF86CFAD),
      error: Color(0xFFE06C75),
    ),
    light: _ThemeColors(
      background: Color(0xFFE6E8EB),
      surface: Color(0xFFFBFBFC),
      onSurface: Color(0xFF383A42),
      primary: Color(0xFF922EAA),
      degree: Color(0xFF1661A6),
      calendar: Color(0xFF85571A),
      explore: Color(0xFF1A6A50),
      error: Color(0xFFE45649),
    ),
    courses: [
      (light: Color(0xFF873BB4), dark: Color(0xFFC177EE)),
      (light: Color(0xFF0B5086), dark: Color(0xFF71BDFB)),
      (light: Color(0xFF8F5C05), dark: Color(0xFFEEBE6F)),
      (light: Color(0xFF1F8059), dark: Color(0xFF88E8C0)),
      (light: Color(0xFF842C4D), dark: Color(0xFFF495B7)),
      (light: Color(0xFF245101), dark: Color(0xFF86B068)),
      (light: Color(0xFF4F4AB0), dark: Color(0xFF9D99FF)),
      (light: Color(0xFF0A6A74), dark: Color(0xFF57B4BF)),
      (light: Color(0xFF724417), dark: Color(0xFFD19966)),
      (light: Color(0xFF713A7B), dark: Color(0xFFE5ABEF)),
    ],
  ),
  AppTheme.monokai: (
    dark: _ThemeColors(
      background: Color(0xFF191B14),
      surface: Color(0xFF282A20),
      onSurface: Color(0xFFF8F8F2),
      primary: Color(0xFFA6E22E),
      degree: Color(0xFFFF63AB),
      calendar: Color(0xFF66D9EF),
      explore: Color(0xFFFFA336),
      error: Color(0xFFF92672),
    ),
    light: _ThemeColors(
      background: Color(0xFFEAF2CE),
      surface: Color(0xFFFBFFEF),
      onSurface: Color(0xFF272A21),
      primary: Color(0xFF527300),
      degree: Color(0xFFBA0062),
      calendar: Color(0xFF006D80),
      explore: Color(0xFFA24C00),
      error: Color(0xFFE14775),
    ),
    courses: [
      (light: Color(0xFF568000), dark: Color(0xFFB5F333)),
      (light: Color(0xFFB5126E), dark: Color(0xFFFF78C3)),
      (light: Color(0xFF05667C), dark: Color(0xFF6ADAF5)),
      (light: Color(0xFF834901), dark: Color(0xFFFFA131)),
      (light: Color(0xFF6537B7), dark: Color(0xFFAD81FF)),
      (light: Color(0xFF004421), dark: Color(0xFF41D68A)),
      (light: Color(0xFF756800), dark: Color(0xFFF7E76F)),
      (light: Color(0xFF294EB1), dark: Color(0xFF749BFF)),
      (light: Color(0xFF882671), dark: Color(0xFFFF9BE6)),
      (light: Color(0xFF067D70), dark: Color(0xFF54C6B8)),
    ],
  ),
  AppTheme.kanagawa: (
    dark: _ThemeColors(
      background: Color(0xFF161B2B),
      surface: Color(0xFF242A3C),
      onSurface: Color(0xFFE5DEBD),
      primary: Color(0xFFE6C384),
      degree: Color(0xFF8DB4E4),
      calendar: Color(0xFFD99572),
      explore: Color(0xFF9EBF9B),
      error: Color(0xFFE82424),
    ),
    light: _ThemeColors(
      background: Color(0xFFE9E1CC),
      surface: Color(0xFFFBF6E8),
      onSurface: Color(0xFF2A3045),
      primary: Color(0xFF293D74),
      degree: Color(0xFF986019),
      calendar: Color(0xFF994431),
      explore: Color(0xFF3A684E),
      error: Color(0xFFC84053),
    ),
    courses: [
      (light: Color(0xFF865B14), dark: Color(0xFFECBA6C)),
      (light: Color(0xFF1C4377), dark: Color(0xFF99C3FC)),
      (light: Color(0xFF511C00), dark: Color(0xFFC78463)),
      (light: Color(0xFF255023), dark: Color(0xFFCBF5C9)),
      (light: Color(0xFF73599A), dark: Color(0xFFA086CA)),
      (light: Color(0xFF177D70), dark: Color(0xFF60ACA1)),
      (light: Color(0xFF763B63), dark: Color(0xFFDDA0C8)),
      (light: Color(0xFF312C5A), dark: Color(0xFFA8A3E4)),
      (light: Color(0xFF506623), dark: Color(0xFFBBD192)),
      (light: Color(0xFF276177), dark: Color(0xFF7CB7CF)),
    ],
  ),
  AppTheme.everforest: (
    dark: _ThemeColors(
      background: Color(0xFF202C29),
      surface: Color(0xFF303E39),
      onSurface: Color(0xFFE5E3CA),
      primary: Color(0xFFB4D192),
      degree: Color(0xFFF0A478),
      calendar: Color(0xFF84CBC4),
      explore: Color(0xFFE597B1),
      error: Color(0xFFE67E80),
    ),
    light: _ThemeColors(
      background: Color(0xFFE5E9D5),
      surface: Color(0xFFFAFAE9),
      onSurface: Color(0xFF37443B),
      primary: Color(0xFF54672C),
      degree: Color(0xFF965027),
      calendar: Color(0xFF266A69),
      explore: Color(0xFF904665),
      error: Color(0xFFF85552),
    ),
    courses: [
      (light: Color(0xFF283410), dark: Color(0xFF9DBC5E)),
      (light: Color(0xFF953309), dark: Color(0xFFF5B79E)),
      (light: Color(0xFF026159), dark: Color(0xFF88E1D9)),
      (light: Color(0xFF611F47), dark: Color(0xFFF280C5)),
      (light: Color(0xFF7C721C), dark: Color(0xFFFAEE85)),
      (light: Color(0xFF4B72AE), dark: Color(0xFF81AEEF)),
      (light: Color(0xFF5F4D78), dark: Color(0xFFBCAAD7)),
      (light: Color(0xFF1D7648), dark: Color(0xFF65BA8D)),
      (light: Color(0xFF64531F), dark: Color(0xFFC6B584)),
      (light: Color(0xFF28747C), dark: Color(0xFF74B7BE)),
    ],
  ),
};

// Choose the widest unoccupied hue gaps first. This keeps workspace accents
// distinct even when both inputs are identical or completely neutral.
_Palette _customPalette(ThemeSeeds seeds) {
  final a = HSLColor.fromColor(seeds.primary);
  final b = HSLColor.fromColor(seeds.accent);
  final start = a.saturation > .03 ? a.hue : b.saturation > .03 ? b.hue : 222.0;
  final hues = [start];
  double distance(double hue) => hues.map((h) {
    final d = (hue - h).abs();
    return d > 180 ? 360 - d : d;
  }).reduce((x, y) => x < y ? x : y);
  if (b.saturation > .03 && distance(b.hue) >= 24) hues.add(b.hue);
  while (hues.length < 4) {
    final sorted = [...hues]..sort();
    sorted.add(sorted.first + 360);
    var gap = 0.0, next = 0.0;
    for (var i = 1; i < sorted.length; i++) {
      final width = sorted[i] - sorted[i - 1];
      if (width > gap) {
        gap = width;
        next = sorted[i] - width / 2;
      }
    }
    hues.add(next % 360);
  }
  final saturation = .48 + .18 * (a.saturation + b.saturation);
  Color tone(double hue, double light, [double? sat]) =>
      HSLColor.fromAHSL(1, hue, sat ?? saturation, light).toColor();

  // Keep the ten calibrated pairs together for colour-blind separation.
  // Compare hue and saturation independently of the chosen display mode.
  double difference(HSLColor seed, Color target) {
    final other = HSLColor.fromColor(target);
    final delta = (seed.hue - other.hue).abs();
    final hue = delta > 180 ? 360 - delta : delta;
    return hue * seed.saturation + 45 * (seed.saturation - other.saturation).abs();
  }

  var matched = _themeColors[AppTheme.tabulr]!;
  var best = double.infinity;
  for (final palette in _themeColors.values) {
    final score = difference(a, palette.light.primary) + difference(b, palette.light.degree);
    if (score < best) {
      matched = palette;
      best = score;
    }
  }

  _ThemeColors mode(bool dark) {
    final reference = dark ? matched.dark : matched.light;
    Color ink(HSLColor seed) => seed.withLightness(
        seed.lightness.clamp(dark ? .63 : .22, dark ? .84 : .44)).toColor();
    final tint = a.saturation * .32;
    final primary = ink(a);
    final accent = ink(b);
    return _ThemeColors(
      background: tone(start, dark ? .075 : .955, tint),
      surface: tone(start, dark ? .12 : .995, tint),
      onSurface: tone(start, dark ? .94 : .12, tint),
      primary: primary,
      degree: accent == primary ? tone(hues[1], dark ? .74 : .36) : accent,
      calendar: tone(hues[2], dark ? .72 : .37),
      explore: tone(hues[3], dark ? .75 : .34),
      error: reference.error,
    );
  }

  return (
    dark: mode(true),
    light: mode(false),
    courses: matched.courses,
  );
}
