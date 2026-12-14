"""Windows checks: Swift grammar and project wiring only; never substitutes for xcodebuild."""
from pathlib import Path
import sys,json,re,plistlib,xml.etree.ElementTree as ET,hashlib

ROOT = Path(__file__).resolve().parents[1]
import os
grammar_path=os.environ.get('SWIFT_GRAMMAR_PATH')
if grammar_path: sys.path.insert(0,grammar_path)
parser=None
try:
    from tree_sitter import Language,Parser
    import tree_sitter_swift
    parser=Parser(Language(tree_sitter_swift.language()))
except ImportError: pass
errors=[];files=sorted(ROOT.glob('Alfarouk*/*.swift'))
if parser:
    for path in files:
        tree=parser.parse(path.read_bytes())
        def inspect(node):
            if node.type=='ERROR' or node.is_missing: errors.append(f'{path.name}:{node.start_point.row+1} {node.type}')
            for child in node.children: inspect(child)
        inspect(tree.root_node)
pbx=(ROOT/'AlfaroukGoals.xcodeproj/project.pbxproj').read_text(encoding='utf-8')
definitions=set(re.findall(r'"([A-F0-9]{24})"\s*=\s*\{',pbx))
references=set(re.findall(r'"([A-F0-9]{24})"',pbx))
assert references<=definitions, references-definitions
for path in files: assert path.name in pbx, f'Not in Xcode project: {path.name}'
info=plistlib.loads((ROOT/'AlfaroukGoals/Info.plist').read_bytes())
assert 'NSFaceIDUsageDescription' in info
ET.parse(ROOT/'AlfaroukGoals.xcodeproj/xcshareddata/xcschemes/AlfaroukGoals.xcscheme')
for path in ROOT.glob('AlfaroukGoals/Assets.xcassets/**/Contents.json'): json.loads(path.read_text())
assert (ROOT/'AlfaroukGoals/Assets.xcassets/AppIcon.appiconset/AppIcon.png').exists()
result={'swiftFiles':len(files),'swiftGrammar':('passed' if not errors else 'failed') if parser else 'NOT RUN: optional tree-sitter grammar unavailable','errors':errors,'projectReferences':'passed','plistSchemeAssets':'passed','xcodeBuild':'NOT RUN: macOS and Apple SDK unavailable on Windows','nativeTests':'NOT RUN: require iOS Simulator','androidSource':'untouched by port tooling'}
(ROOT/'VALIDATION.json').write_text(json.dumps(result,ensure_ascii=False,indent=2),encoding='utf-8')
print(json.dumps(result,ensure_ascii=False,indent=2))
if errors: raise SystemExit(1)
