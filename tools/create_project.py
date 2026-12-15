"""Reproduce the Xcode project without installing XcodeGen. No user data is read."""
from pathlib import Path
import hashlib, json, plistlib

ROOT = Path(__file__).resolve().parents[1]
def uid(s): return hashlib.sha256(s.encode()).hexdigest()[:24].upper()
objects = {}
def add(name, value):
    key = uid(name); objects[key] = value; return key
def quote(s): return json.dumps(s, ensure_ascii=False)
def render(value):
    if isinstance(value, dict): return '{ ' + ' '.join(f'{quote(k)} = {render(v)};' for k,v in value.items()) + ' }'
    if isinstance(value, list): return '( ' + ', '.join(render(v) for v in value) + ' )'
    return quote(str(value))

info = {
    'CFBundleDevelopmentRegion':'ar', 'CFBundleDisplayName':'أهداف الفاروق', 'CFBundleExecutable':'$(EXECUTABLE_NAME)',
    'CFBundleIdentifier':'com.alfarouk.goals.ios', 'CFBundleInfoDictionaryVersion':'6.0', 'CFBundleName':'$(PRODUCT_NAME)',
    'CFBundlePackageType':'APPL', 'CFBundleShortVersionString':'$(MARKETING_VERSION)', 'CFBundleVersion':'$(CURRENT_PROJECT_VERSION)',
    'UIAppFonts':['ContentAssets/uthmanic.ttf','ContentAssets/IBMPlexSansArabic-Regular.ttf','ContentAssets/IBMPlexSansArabic-Medium.ttf','ContentAssets/IBMPlexSansArabic-Bold.ttf'], 'LSRequiresIPhoneOS':True, 'NSFaceIDUsageDescription':'فتح سجل أهداف الفاروق وحماية بياناتك الشخصية.',
    'UILaunchScreen':{}, 'UISupportedInterfaceOrientations':['UIInterfaceOrientationPortrait','UIInterfaceOrientationLandscapeLeft','UIInterfaceOrientationLandscapeRight'],
    'UIApplicationSupportsIndirectInputEvents':True,
    'LSSupportsOpeningDocumentsInPlace':True,
    'CFBundleDocumentTypes':[{'CFBundleTypeName':'نسخة أهداف الفاروق','CFBundleTypeRole':'Viewer','LSHandlerRank':'Alternate','LSItemContentTypes':['public.json','public.data']}],
}
(ROOT/'AlfaroukGoals/Info.plist').write_bytes(plistlib.dumps(info,sort_keys=False))
source_refs, build_refs = [], []
for path in sorted((ROOT/'AlfaroukGoals').glob('*.swift')):
    ref = add(path.name, {'isa':'PBXFileReference','lastKnownFileType':'sourcecode.swift','path':path.name,'sourceTree':'<group>'})
    source_refs.append(ref); build_refs.append(add('build:'+path.name,{'isa':'PBXBuildFile','fileRef':ref}))
assets = add('assets',{'isa':'PBXFileReference','lastKnownFileType':'folder.assetcatalog','path':'Assets.xcassets','sourceTree':'<group>'})
asset_build = add('asset-build',{'isa':'PBXBuildFile','fileRef':assets})
info_ref = add('info',{'isa':'PBXFileReference','lastKnownFileType':'text.plist.xml','path':'Info.plist','sourceTree':'<group>'})
resource_ref = add('resource-folder',{'isa':'PBXFileReference','lastKnownFileType':'folder','path':'ContentAssets','sourceTree':'<group>'})
resource_build = add('resource-build',{'isa':'PBXBuildFile','fileRef':resource_ref})
app_group = add('app-group',{'isa':'PBXGroup','children':source_refs+[assets,info_ref,resource_ref],'path':'AlfaroukGoals','sourceTree':'<group>'})
product = add('product',{'isa':'PBXFileReference','explicitFileType':'wrapper.application','path':'AlfaroukGoals.app','sourceTree':'BUILT_PRODUCTS_DIR'})
test_product = add('test-product',{'isa':'PBXFileReference','explicitFileType':'wrapper.cfbundle','path':'AlfaroukGoalsTests.xctest','sourceTree':'BUILT_PRODUCTS_DIR'})
test_ref = add('test-ref',{'isa':'PBXFileReference','lastKnownFileType':'sourcecode.swift','path':'CoreTests.swift','sourceTree':'<group>'})
test_group = add('test-group',{'isa':'PBXGroup','children':[test_ref],'path':'AlfaroukGoalsTests','sourceTree':'<group>'})
products = add('products',{'isa':'PBXGroup','children':[product,test_product],'name':'Products','sourceTree':'<group>'})
group = add('root-group',{'isa':'PBXGroup','children':[app_group,test_group,products],'sourceTree':'<group>'})
sources = add('sources',{'isa':'PBXSourcesBuildPhase','buildActionMask':2147483647,'files':build_refs,'runOnlyForDeploymentPostprocessing':0})
resources = add('resources',{'isa':'PBXResourcesBuildPhase','buildActionMask':2147483647,'files':[asset_build,resource_build],'runOnlyForDeploymentPostprocessing':0})
frameworks = add('frameworks',{'isa':'PBXFrameworksBuildPhase','buildActionMask':2147483647,'files':[],'runOnlyForDeploymentPostprocessing':0})
test_build = add('test-build',{'isa':'PBXBuildFile','fileRef':test_ref})
test_sources = add('test-sources',{'isa':'PBXSourcesBuildPhase','buildActionMask':2147483647,'files':[test_build],'runOnlyForDeploymentPostprocessing':0})
test_frameworks = add('test-frameworks',{'isa':'PBXFrameworksBuildPhase','buildActionMask':2147483647,'files':[],'runOnlyForDeploymentPostprocessing':0})
def configs(prefix, settings):
    ids = []
    for mode in ['Debug','Release']:
        config = dict(settings)
        config.update({'SWIFT_OPTIMIZATION_LEVEL':'-Onone' if mode == 'Debug' else '-O','DEBUG_INFORMATION_FORMAT':'dwarf' if mode == 'Debug' else 'dwarf-with-dsym'})
        if mode == 'Debug': config['SWIFT_ACTIVE_COMPILATION_CONDITIONS'] = 'DEBUG'
        ids.append(add(prefix+mode,{'isa':'XCBuildConfiguration','buildSettings':config,'name':mode}))
    return add(prefix+'configs',{'isa':'XCConfigurationList','buildConfigurations':ids,'defaultConfigurationIsVisible':0,'defaultConfigurationName':'Release'})
common = {'SDKROOT':'iphoneos','IPHONEOS_DEPLOYMENT_TARGET':'17.0','SWIFT_VERSION':'5.0','CLANG_ENABLE_MODULES':'YES','CLANG_ENABLE_OBJC_ARC':'YES','ENABLE_TESTABILITY':'YES'}
project_configs = configs('project-',common)
app_configs = configs('app-',{'PRODUCT_BUNDLE_IDENTIFIER':'com.alfarouk.goals.ios','PRODUCT_NAME':'$(TARGET_NAME)','INFOPLIST_FILE':'AlfaroukGoals/Info.plist','TARGETED_DEVICE_FAMILY':'1,2','MARKETING_VERSION':'0.5.1','CURRENT_PROJECT_VERSION':'6','CODE_SIGN_STYLE':'Automatic','ASSETCATALOG_COMPILER_APPICON_NAME':'AppIcon','OTHER_LDFLAGS':'$(inherited) -lz','SWIFT_EMIT_LOC_STRINGS':'YES','ENABLE_USER_SCRIPT_SANDBOXING':'YES'})
for mode in ['Debug','Release']:
    objects[uid('app-'+mode)]['buildSettings']['CODE_SIGN_ENTITLEMENTS[sdk=iphonesimulator*]'] = 'AlfaroukGoals/Simulator.entitlements'
test_configs = configs('test-',{'PRODUCT_BUNDLE_IDENTIFIER':'com.alfarouk.goals.ios.tests','PRODUCT_NAME':'$(TARGET_NAME)','GENERATE_INFOPLIST_FILE':'YES','TEST_HOST':'$(BUILT_PRODUCTS_DIR)/AlfaroukGoals.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/AlfaroukGoals','BUNDLE_LOADER':'$(TEST_HOST)','CODE_SIGN_STYLE':'Automatic','TARGETED_DEVICE_FAMILY':'1,2'})
target = add('target',{'isa':'PBXNativeTarget','buildConfigurationList':app_configs,'buildPhases':[sources,frameworks,resources],'buildRules':[],'dependencies':[],'name':'AlfaroukGoals','productName':'AlfaroukGoals','productReference':product,'productType':'com.apple.product-type.application'})
proxy = add('proxy',{'isa':'PBXContainerItemProxy','containerPortal':uid('project'),'proxyType':1,'remoteGlobalIDString':target,'remoteInfo':'AlfaroukGoals'})
dependency = add('dependency',{'isa':'PBXTargetDependency','target':target,'targetProxy':proxy})
test_target = add('test-target',{'isa':'PBXNativeTarget','buildConfigurationList':test_configs,'buildPhases':[test_sources,test_frameworks],'buildRules':[],'dependencies':[dependency],'name':'AlfaroukGoalsTests','productName':'AlfaroukGoalsTests','productReference':test_product,'productType':'com.apple.product-type.bundle.unit-test'})
ui_ref = add('ui-ref',{'isa':'PBXFileReference','lastKnownFileType':'sourcecode.swift','path':'SmokeTests.swift','sourceTree':'<group>'})
ui_group = add('ui-group',{'isa':'PBXGroup','children':[ui_ref],'path':'AlfaroukGoalsUITests','sourceTree':'<group>'})
objects[group]['children'].append(ui_group)
ui_product = add('ui-product',{'isa':'PBXFileReference','explicitFileType':'wrapper.cfbundle','path':'AlfaroukGoalsUITests.xctest','sourceTree':'BUILT_PRODUCTS_DIR'})
objects[products]['children'].append(ui_product)
ui_build = add('ui-build',{'isa':'PBXBuildFile','fileRef':ui_ref})
ui_sources = add('ui-sources',{'isa':'PBXSourcesBuildPhase','buildActionMask':2147483647,'files':[ui_build],'runOnlyForDeploymentPostprocessing':0})
ui_frameworks = add('ui-frameworks',{'isa':'PBXFrameworksBuildPhase','buildActionMask':2147483647,'files':[],'runOnlyForDeploymentPostprocessing':0})
ui_configs = configs('ui-',{'PRODUCT_BUNDLE_IDENTIFIER':'com.alfarouk.goals.ios.uitests','PRODUCT_NAME':'$(TARGET_NAME)','GENERATE_INFOPLIST_FILE':'YES','TEST_TARGET_NAME':'AlfaroukGoals','CODE_SIGN_STYLE':'Automatic','TARGETED_DEVICE_FAMILY':'1,2'})
ui_target = add('ui-target',{'isa':'PBXNativeTarget','buildConfigurationList':ui_configs,'buildPhases':[ui_sources,ui_frameworks],'buildRules':[],'dependencies':[dependency],'name':'AlfaroukGoalsUITests','productName':'AlfaroukGoalsUITests','productReference':ui_product,'productType':'com.apple.product-type.bundle.ui-testing'})
project = add('project',{'isa':'PBXProject','attributes':{'BuildIndependentTargetsInParallel':'YES','LastUpgradeCheck':'1600'},'buildConfigurationList':project_configs,'compatibilityVersion':'Xcode 14.0','developmentRegion':'ar','hasScannedForEncodings':0,'knownRegions':['ar','en','Base'],'mainGroup':group,'productRefGroup':products,'projectDirPath':'','projectRoot':'','targets':[target,test_target,ui_target]})
directory = ROOT/'AlfaroukGoals.xcodeproj'; directory.mkdir(exist_ok=True)
text = '// !$*UTF8*$!\n' + render({'archiveVersion':1,'classes':{},'objectVersion':56,'objects':objects,'rootObject':project}) + '\n'
(directory/'project.pbxproj').write_text(text,encoding='utf-8')
schemes = directory/'xcshareddata/xcschemes'; schemes.mkdir(parents=True,exist_ok=True)
def reference(ident, name): return f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{ident}" BuildableName="{name}" BlueprintName="{name.split(".")[0]}" ReferencedContainer="container:AlfaroukGoals.xcodeproj"/>'
(schemes/'AlfaroukGoals.xcscheme').write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="1600" version="1.3"><BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{reference(target,'AlfaroukGoals.app')}</BuildActionEntry></BuildActionEntries></BuildAction><TestAction buildConfiguration="Debug" shouldUseLaunchSchemeArgsEnv="YES"><Testables><TestableReference skipped="NO">{reference(test_target,'AlfaroukGoalsTests.xctest')}</TestableReference><TestableReference skipped="NO">{reference(ui_target,'AlfaroukGoalsUITests.xctest')}</TestableReference></Testables></TestAction><LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES"><BuildableProductRunnable runnableDebuggingMode="0">{reference(target,'AlfaroukGoals.app')}</BuildableProductRunnable></LaunchAction><ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES"><BuildableProductRunnable runnableDebuggingMode="0">{reference(target,'AlfaroukGoals.app')}</BuildableProductRunnable></ProfileAction><AnalyzeAction buildConfiguration="Debug"/><ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/></Scheme>''',encoding='utf-8')
catalog = ROOT/'AlfaroukGoals/Assets.xcassets'; icon = catalog/'AppIcon.appiconset'; icon.mkdir(parents=True,exist_ok=True)
(catalog/'Contents.json').write_text(json.dumps({'info':{'author':'xcode','version':1}}))
(icon/'Contents.json').write_text(json.dumps({'images':[{'filename':'AppIcon.png','idiom':'universal','platform':'ios','size':'1024x1024'}],'info':{'author':'xcode','version':1}}))
print('Generated app and XCTest targets')

