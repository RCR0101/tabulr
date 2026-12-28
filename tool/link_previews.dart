import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:timetable_maker/widgets/common/tabulr_mark.dart';

const origin = 'https://tabulr.net';
typedef Preview =
    (String heading, String description, IconData icon, Color accent);
const blue = Color(0xff91adff);
const mint = Color(0xff62e3cf);
const lilac = Color(0xffc5adff);
const gold = Color(0xffffcf79);
const coral = Color(0xffff9d95);

// Public copy only. Never interpolate a student, share code or query string.
const previews = <String, Preview>{
  'home': (
    'Plan your\nsemester',
    'Build clash-free timetables, track your CGPA and find study materials for BITS Pilani, Goa and Hyderabad.',
    Icons.view_week_rounded,
    blue,
  ),
  'timetables': (
    'My\ntimetables',
    'Build a clash-free week from the course booklet. Save alternatives and compare your options before registration.',
    Icons.calendar_view_week_rounded,
    blue,
  ),
  'calendar': (
    'Calendar',
    'See classes, exams and events together in your BITS calendar.',
    Icons.calendar_month_rounded,
    coral,
  ),
  'free-slots': (
    'Free time',
    'Find a gap in everyone’s timetable for a study session, a meeting or chai.',
    Icons.groups_rounded,
    mint,
  ),
  'cgpa': (
    'CGPA\ncalculator',
    'Try different grades and see what you need this semester to reach your target CGPA.',
    Icons.calculate_rounded,
    lilac,
  ),
  'exam-seating': (
    'Exam\nseating',
    'Look up your room and seat before the next midsem or compre.',
    Icons.event_seat_rounded,
    gold,
  ),
  'acad-drives': (
    'Acad\nDrives',
    'Find past papers, handouts and notes for your BITS courses.',
    Icons.folder_copy_rounded,
    mint,
  ),
  'professors': (
    'Faculty',
    'Find a professor’s chamber, contact details and courses on your campus.',
    Icons.person_search_rounded,
    gold,
  ),
  'announcements': (
    'Course\nupdates',
    'Catch up on class announcements shared by students on your campus.',
    Icons.campaign_rounded,
    coral,
  ),
  'minors': (
    'Minors',
    'Explore minor programmes and check which courses count towards each one.',
    Icons.workspace_premium_rounded,
    lilac,
  ),
  'faq': (
    'Academic\nrules',
    'Find answers about attendance, registration, grading and academic policies at BITS.',
    Icons.quiz_rounded,
    mint,
  ),
  'bug-report': (
    'Report a\nproblem',
    'Tell the Tabulr team what went wrong and track your reports.',
    Icons.bug_report_rounded,
    coral,
  ),
  'admin': (
    'Admin',
    'Open the Tabulr administration panel. Administrator access required.',
    Icons.admin_panel_settings_rounded,
    blue,
  ),
  'sample-timetables': (
    'Sample\ntimetables',
    'Start with a sample timetable for your branch and semester, then make it your own.',
    Icons.dashboard_rounded,
    mint,
  ),
  'course-guide': (
    'Curriculum',
    'Explore your branch’s courses semester by semester.',
    Icons.menu_book_rounded,
    gold,
  ),
  'catalog': (
    'Course\ncatalog',
    'Search BITS courses by name or code and check units, prerequisites and past offerings.',
    Icons.library_books_rounded,
    lilac,
  ),
  'semester-plan': (
    'Semester\nplanner',
    'Map out future semesters, check prerequisites and balance your credits at BITS.',
    Icons.view_column_rounded,
    lilac,
  ),
  'status': (
    'Service\nstatus',
    'Check Tabulr services and see when your campus data last changed.',
    Icons.monitor_heart_rounded,
    mint,
  ),
  'degree-audit': (
    'Degree\naudit',
    'Review your degree requirements and see which core courses you still need.',
    Icons.fact_check_rounded,
    mint,
  ),
  'electives': (
    'Electives',
    'Explore electives that fit your timetable and degree requirements.',
    Icons.school_rounded,
    blue,
  ),
  'compare': (
    'Compare\nweeks',
    'Put two timetables side by side and see which classes and free hours change.',
    Icons.compare_rounded,
    gold,
  ),
  'credits': (
    'Behind\nTabulr',
    'Meet the people who built Tabulr for BITS students.',
    Icons.favorite_rounded,
    coral,
  ),
  'guide': (
    'Using\nTabulr',
    'Learn how to build your first timetable, find free slots and plan registration.',
    Icons.auto_stories_rounded,
    blue,
  ),
  'profile': (
    'Your\nprofile',
    'Sign in to check your BITS ID, branch and semester on Tabulr.',
    Icons.badge_rounded,
    lilac,
  ),
  'shared': (
    'Shared\ntimetable',
    'Someone shared a week with you. Open it in Tabulr to review the classes and free slots.',
    Icons.ios_share_rounded,
    mint,
  ),
};

String previewHtml(String shell, String slug) {
  final (heading, description, _, _) = previews[slug]!;
  final root = slug == 'home';
  final title =
      root
          ? 'Tabulr — BITS Pilani Timetable Maker'
          : "${heading.replaceAll('\n', ' ')} · Tabulr";
  final url = '$origin/${root ? "" : slug}';
  final image = '$origin/previews/$slug.png';
  const escape = HtmlEscape(HtmlEscapeMode.attribute);
  final name = escape.convert(title);
  final summary = escape.convert(description);
  // Keep the Flutter bootstrap, CSP and auth flow identical on every route.
  // Social scrapers only need the initial HTML. Put the tags before scripts.
  final tags = [
    if (!root) '<title>$name</title>',
    if (!root) '<meta name="robots" content="noindex">',
    '<meta name="description" content="$summary">',
    if (slug != 'shared') ...[
      '<link rel="canonical" href="$url">',
      '<meta property="og:url" content="$url">',
    ],
    '<meta property="og:type" content="website">',
    '<meta property="og:site_name" content="Tabulr">',
    '<meta property="og:locale" content="en_IN">',
    '<meta property="og:title" content="$name">',
    '<meta property="og:description" content="$summary">',
    '<meta property="og:image" content="$image">',
    '<meta property="og:image:type" content="image/png">',
    '<meta property="og:image:width" content="1200">',
    '<meta property="og:image:height" content="630">',
    '<meta property="og:image:alt" content="$name">',
    '<meta name="twitter:card" content="summary_large_image">',
    '<meta name="twitter:title" content="$name">',
    '<meta name="twitter:description" content="$summary">',
    '<meta name="twitter:image" content="$image">',
  ];
  var html = shell
      .replaceAll(
        RegExp(
          r'<meta (?:property="og:|name="twitter:|name="description"|name="robots")[^>]*>',
        ),
        '',
      )
      .replaceAll(RegExp(r'<link rel="canonical"[^>]*>'), '');
  if (!root) html = html.replaceFirst(RegExp(r'<title>[^<]*</title>'), '');
  const charset = '<meta charset="UTF-8">';
  return html.replaceFirst(charset, '$charset\n  ${tags.join("\n  ")}');
}

Future<Uint8List> renderCard(String slug) async {
  final (title, _, icon, color) = previews[slug]!;
  final recording = ui.PictureRecorder();
  final canvas = Canvas(recording);
  const bg = Color(0xff101738);
  // Integer strips keep the gradient free of noisy dithering in the PNG.
  final wash = Paint()..isAntiAlias = false;
  for (var i = 0; i < 1200; i++) {
    wash.color = Color.lerp(bg, color, .23 * i / 1200)!;
    canvas.drawRect(Rect.fromLTWH(i.toDouble(), 0, 1, 630), wash);
  }

  void tile(double x, double y, double w, Color tint) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, w, w),
        Radius.circular(w * .27),
      ),
      Paint()..color = tint,
    );
  }

  void text(
    String label,
    Offset point,
    double size,
    Color ink, {
    String font = 'SpaceGrotesk',
    double? maxWidth,
    bool center = false,
  }) {
    final painter = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: label,
        style: TextStyle(
          fontFamily: font,
          fontSize: size,
          height: 1.04,
          fontWeight:
              font == 'MaterialIcons' ? FontWeight.normal : FontWeight.w700,
          letterSpacing: font == 'SpaceGrotesk' ? -size * .046 : 0,
          color: ink,
        ),
      ),
    );
    painter.layout();
    final scale =
        maxWidth != null && painter.width > maxWidth
            ? maxWidth / painter.width
            : 1.0;
    canvas.save();
    canvas.translate(point.dx, point.dy);
    canvas.scale(scale);
    painter.paint(
      canvas,
      Offset(center ? -painter.width / 2 : 0, -painter.height / 2),
    );
    canvas.restore();
    painter.dispose();
  }

  for (final (y, (start, end)) in TabulrMark.rows.indexed) {
    for (var x = start; x <= end; x++) {
      tile(
        79 + x * 13,
        75 + y * 13,
        11,
        TabulrMark.tileColor(x, y, dark: true),
      );
    }
  }
  text('tabulr', const Offset(156, 98), 60, Colors.white);
  text(title, const Offset(74, 320), 112, Colors.white, maxWidth: 588);
  text(
    'tabulr.net${slug == "home" || slug == "shared" ? "" : "/$slug"}',
    const Offset(80, 532),
    32,
    color,
    font: 'Inter',
  );

  // The expanded mark frames the destination glyph. Keep the silhouette
  // legible when the client shrinks the image to a chat thumbnail.
  canvas.translate(945, 313);
  canvas.rotate(-.105);
  for (final (y, (start, end)) in TabulrMark.rows.indexed) {
    for (var x = start; x <= end; x++) {
      final t =
          ((x * 7 + y * 3 + previews.keys.toList().indexOf(slug)) % 9) / 10;
      tile(
        -249 + x * 102,
        -198 + y * 102,
        90,
        Color.lerp(bg, color, .12 + .68 * t)!,
      );
    }
  }
  tile(-145, -145, 290, bg);
  tile(-133, -133, 266, color);
  text(
    String.fromCharCode(icon.codePoint),
    Offset.zero,
    172,
    bg,
    font: icon.fontFamily!,
    center: true,
  );
  final picture = recording.endRecording();
  final image = await picture.toImage(1200, 630);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return png!.buffer.asUint8List();
}
