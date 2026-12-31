"""Index common Flutter interaction sites against explicit local test runs.

This is a lexical index, not a claim that executing a line activated a widget.
Run from the repository root after collecting LCOV files.
"""
import argparse
import csv
from collections import Counter
from pathlib import Path
import re

out = Path('build/interaction-audit')
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('reports', nargs='*', type=Path,
                    default=[out / f'{name}.info' for name in ('ui', 'own', 'team')])
parser.add_argument('--output', type=Path, default=out / 'interaction-sites.csv')
args = parser.parse_args()
coverage = {}
for report in args.reports:
    source = None
    for line in report.read_text().splitlines():
        if line.startswith('SF:'):
            source = line[3:]
        if line.startswith('DA:') and source:
            number, count, *_ = line[3:].split(',')
            key = (source, int(number))
            coverage[key] = coverage.get(key, 0) + int(count)

patterns = {
    'modal': r'AppDialog\.(?:adaptive|panel|sheet|open|confirmLeave|confirm|input)|show(?:GeneralDialog|Dialog|ModalBottomSheet|DatePicker|DateRangePicker|TimePicker|CupertinoDialog)',
    'menu': r'PopupMenuButton|DropdownButton(?:FormField)?|AppDropdown|DropdownMenu|MenuAnchor|showMenu|SegmentedButton',
    'expand': r'ExpansionTile|ExpansionPanelList',
    'input': r'TextField|TextFormField|AppSearchField|SwitchListTile|CheckboxListTile|FilterChip|ChoiceChip|Checkbox|RadioListTile|Switch|Slider',
    'action': r'(?:TextButton|IconButton|FilledButton|FloatingActionButton|ElevatedButton|OutlinedButton|AppButton|AppTappable|ListTile|InkWell|GestureDetector|AppActionRow)(?:\.icon|\.outlined|\.tonalIcon|\.tonal|\.extended)?',
}
sites = []
for path in sorted(Path('lib').rglob('*.dart')):
    if path.name == 'app_dialog.dart':
        continue
    for number, line in enumerate(path.read_text().splitlines(), 1):
        if line.lstrip().startswith(('//','*','/*')):
            continue
        for kind, pattern in patterns.items():
            for match in re.finditer(r'\b(' + pattern + r')\b(?:<.*?>)?\s*\(',line):
                count = coverage.get((str(path),number))
                signal = 'unmapped' if count is None else 'hit' if count else 'zero'
                sites.append([str(path),number,kind,match[1],signal,line.strip()[:150]])
args.output.parent.mkdir(exist_ok=True, parents=True)
with args.output.open('w',newline='') as file:
    writer = csv.writer(file)
    writer.writerow(['Dart file','Line','Category','Control or call','LCOV line','Source excerpt'])
    writer.writerows(sites)
print(len(sites),len({row[0] for row in sites}))
for kind in patterns:
    print(kind,Counter(r[4] for r in sites if r[2]==kind))
print('Unhit modal sites', Counter(Path(r[0]).stem for r in sites if r[2]=='modal' and r[4]!='hit'))
