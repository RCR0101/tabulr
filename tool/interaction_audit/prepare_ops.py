"""Generate an offline, disposable admin interaction audit inside build/.

Run from the repo root, then run flutter test --no-pub -r expanded
build/interaction-audit/ops_test.dart. No application files are modified.
"""

from pathlib import Path
import re

out = Path("build/interaction-audit/ops-src")
out.mkdir(exist_ok=True, parents=True)
(out.parent / "ops").mkdir(exist_ok=True)
(out.parent / "ops_test.dart").write_text(
    Path(__file__).with_name("ops_test.dart.in").read_text()
)


def read(path):
    p = Path("lib/" + path + ".dart")
    return re.sub(
        r"(import|export) '((?!dart:|package:)[^']+)'",
        lambda m: m[1]
        + " 'package:timetable_maker/"
        + str((p.parent / m[2]).resolve().relative_to(Path("lib").resolve()))
        + "'",
        p.read_text(),
    )


(out / "fixtures.dart").write_text(
    "import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';\nfinal db = FakeFirebaseFirestore();"
)
# These widgets have no injectable admin or data source. Copy them in
# isolation, use the in-memory test database and render the admin branch.
for feature in [
    "academic_calendar",
    "branch_group",
    "duplicate_courses",
    "minor",
    "prerequisites",
    "professor",
    "exam_seating",
]:
    src = read("screens/admin/" + feature + "_management_screen")
    if feature in ["academic_calendar", "branch_group", "duplicate_courses", "minor"]:
        service = feature + "_service"
        s = read("services/data/" + service)
        (out / (service + ".dart")).write_text(
            "import 'fixtures.dart';\n" + s.replace("FirebaseFirestore.instance", "db")
        )
        src = src.replace(
            "package:timetable_maker/services/data/" + service + ".dart",
            service + ".dart",
        )
    (out / (feature + ".dart")).write_text(
        src.replace("!AdminService().isAdmin", "false")
    )
p = out / "academic_calendar.dart"
p.write_text(
    p.read_text().replace(
        "await _service.load(campusId: campusId, force: true)",
        """[AcademicCalendarEvent(date:DateTime(2027,1,6),endDate:DateTime(2027,1,9),category:AcademicEventCategory.deadline,label:'Last day to register for the second semester and submit a change request')]""",
    )
)
# The file picker and parser are outside this audit. Open the real confirmation
# with an example of a failed parse and two disruptive diffs.
s = read("widgets/admin/timetable_upload_section")
s = s.replace(
    "  AdminService get _adminService",
    """  void showExample()=> _showTimetableDiff({for (final id in ['hyderabad','pilani','goa']) id: TimetablePreview.fromMap({'term':'2026-27-2','live':225,'parsed':220,'added':15,'removed':20,'changed':120,'unchanged':85,'addedSample':[for(var i=210;i<220;i++) 'CS F$i'],'removedSample':[for(var i=310;i<320;i++) 'EEE F$i'],'changedSample':[for(var i=410;i<420;i++) 'BIOT F$i'],'problems': [if(id=='goa') 'No class hours could be read on page 12.']})});
  AdminService get _adminService""",
)
(out / "upload.dart").write_text(s)

# Enter handlers normally reached via live records. Generated files stay in
# build/ and retain the app's dialog content, controls and navigation.
(out.parent / "ops-after").mkdir(exist_ok=True)
for feature, marker, handler in [
    ("exam_seating", "_showDialog", "_showDialog(existing:{'docId':'CS_F211','rooms':[]})"),
    ("professor", "_showDialog", "_showDialog(existing:{'name':'Professor Example','docId':'test'})"),
    ("minor", "_delete", "_delete(const MinorProgramme(id:'minor', name:'Computing and Intelligence'))"),
    ("prerequisites", "_delete", "_delete(const CoursePrerequisites(courseCode:'CS F211',groups:[],hasPrerequisites:true))"),
    ("duplicate_courses", "_confirmDiscard", "_confirmDiscard()"),
]:
    p = out / (feature + ".dart")
    src = p.read_text()
    i = src.index("  Future<" + ("bool" if feature == "duplicate_courses" else "void") + "> " + marker)
    p.write_text(src[:i] + "  void example()=>" + handler + ";\n" + src[i:])

cal = read("screens/calendar_screen")
(out / "agenda.dart").write_text(cal.replace(
    "  void _showSlotMenu(",
    """  CalendarItem get exampleItem => CalendarItem(type:CalendarItemType.classSlot,title:'CS F111',subtitle:'L1',hour:1,color:Colors.blue,slotKey:'class-0-1');
    void dayDemo()=>_showDayMenu(DayOfWeek.M);
    void slotDemo()=>_showSlotMenu(exampleItem);
    void clashDemo(){
      _calendar.events.add(CalendarEvent(id:'a',title:'Demo',type:'custom',day:DayOfWeek.M,hour:1));
      _onTimetableChanged(_calendar.timetables.first);
    }
    void chooseDemo()=>_showTimetablePicker();
    void datesDemo()=>_showAcademicCalendar();
    void idDemo()=>_editStudentId();
    void detailDemo()=>_showItemDetail(context,exampleItem);
  void _showSlotMenu("""))
(out / "calendar_week.dart").write_text(read("screens/calendar_week").replace("part of 'calendar_screen.dart';","part of 'agenda.dart';"))
(out / "exam.dart").write_text(read("screens/exam_seating_screen").replace(
    "  Future<void> _importCoursesFromTimetable()",
    "  void example()=>_importCoursesFromTimetable();\n  Future<void> _importCoursesFromTimetable()"
).replace("final allTimetables = await _timetables.getAllTimetables();","final allTimetables = auditWeeks;") + "\nlate List<Timetable> auditWeeks;\n")

(out / "dates.dart").write_text(read("widgets/admin/semester_dates_section").replace(
    "await ConfigService().datesForEditing()", "ConfigService().semesterDates"
).replace("  Future<void> _pickSemesterDate(", "  void example()=>_pickSemesterDate('semesterStart');\n  Future<void> _pickSemesterDate("))

(out / "progress.dart").write_text("import 'dart:async';\n" + read("widgets/acad_drives/drive_download").replace(
    "if (!kIsWeb)", "if (false)"
).replace("if (!StudentFeature.zip.enabled)", "if (false)").replace(
    "await widget.service.ensureFileToken();", "await Completer<void>().future;"
))
(out / "notices.dart").write_text(read("widgets/admin/upstream_notices_panel").replace(
    "await AdminService().rebuildProfessorSchedules(usePending: true)",
    "{'respelled':['Professor A → Professor A. Kumar']}"
).replace("await _close(d.reference, 'done');", "").replace(
    "TimetableChangesReview(noticeId: d.id)", "TimetableChangesReview(noticeId:d.id,preview: examplePreview)"
) + "\nlate Map<String,dynamic> examplePreview;\n")

# Render the dashboard's code picker on a minimal page without starting the
# scheduled data freshness checks or hydrating dashboard controls.
src = read("screens/admin_screen")
(out / "todo.dart").write_text(src[:src.index("class AdminScreen")] + """
class TodoExample extends StatelessWidget {
 const TodoExample({super.key});
 @override
 Widget build(BuildContext context) {
   void _open(AdminPage page, [String? campus]) {}
""" + src[src.index("  Future<void> _openTodo("):src.index("  Widget _manageRow(")] + """
   return Scaffold(body: TextButton(onPressed:()=>_openTodo(AdminTodo(
      title:'Courses missing sections', detail:'Review these courses before registration.', page:AdminPage.courses,
      codes:[for(var i=211;i<242;i++) 'CS F$i'])),child: const Text('Review')));
 }
}
""")

p = out / "prerequisites.dart"
p.write_text(p.read_text().replace(
    '  void example()',
    '''  void denseExample()=> _openEditor(CoursePrerequisites(
      courseCode:'CS F211', hasPrerequisites:true,groups:[
        for(var i=1;i<=10;i++) PrerequisiteGroup([
          Prerequisite(courseCode:'CS F${211+i}',type:'pre'),
          if(i==10) Prerequisite(courseCode:'CS F222',type:'pre'),
        ]),
      ]));
  void example()'''))
