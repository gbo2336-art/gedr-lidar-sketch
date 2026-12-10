// Deterministic native Xcode project; no npm dependencies or prebuild regeneration.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const zlib = require('node:zlib');
const root = path.resolve(__dirname, '..');
const id = name => crypto.createHash('sha1').update(name).digest('hex').slice(0,24).toUpperCase();
const q = value => JSON.stringify(value);
const write = (file, value) => { const dest=path.join(root,file);fs.mkdirSync(path.dirname(dest),{recursive:true});fs.writeFileSync(dest,value); };
function files(dir) { return fs.readdirSync(dir,{withFileTypes:true}).flatMap(e=>e.isDirectory()?files(path.join(dir,e.name)):[path.join(dir,e.name)]); }
const sources = files(path.join(root,'ios/GEDRLiDARSketch')).filter(f=>f.endsWith('.swift')).map(f=>path.relative(path.join(root,'ios'),f).replaceAll('\\','/')).sort();
const objects=[];
function object(key,body) { objects.push(`${id(key)} = { ${body} };`); }
const list = keys => `(${keys.map(id).join(',')}${keys.length?',':''})`;
for (const source of sources) {
  object(source,`isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = ${q(source)}; sourceTree = "<group>";`);
  object('build:'+source,`isa = PBXBuildFile; fileRef = ${id(source)};`);
}
object('assets','isa = PBXFileReference; lastKnownFileType = folder.assetcatalog; path = GEDRLiDARSketch/Assets.xcassets; sourceTree = "<group>";');
object('assets-build',`isa = PBXBuildFile; fileRef = ${id('assets')};`);
object('app','isa = PBXFileReference; explicitFileType = wrapper.application; path = GEDRLiDARSketch.app; sourceTree = BUILT_PRODUCTS_DIR;');
object('products',`isa = PBXGroup; children = ${list(['app'])}; name = Products; sourceTree = "<group>";`);
object('main',`isa = PBXGroup; children = ${list([...sources,'assets','products'])}; sourceTree = "<group>";`);
object('sources',`isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = ${list(sources.map(s=>'build:'+s))}; runOnlyForDeploymentPostprocessing = 0;`);
object('frameworks','isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0;');
object('resources',`isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = ${list(['assets-build'])}; runOnlyForDeploymentPostprocessing = 0;`);
for (const config of ['Debug','Release']) {
  object('project:'+config,`isa = XCBuildConfiguration; name = ${config}; buildSettings = { CLANG_ENABLE_MODULES = YES; SDKROOT = iphoneos; IPHONEOS_DEPLOYMENT_TARGET = 17.0; SWIFT_VERSION = 5.0; ${config==='Debug'?'SWIFT_OPTIMIZATION_LEVEL = "-Onone"; DEBUG_INFORMATION_FORMAT = dwarf;':'SWIFT_COMPILATION_MODE = wholemodule; DEBUG_INFORMATION_FORMAT = "dwarf-with-dsym";'} };`);
  object('target:'+config,`isa = XCBuildConfiguration; name = ${config}; buildSettings = { PRODUCT_NAME = "$(TARGET_NAME)"; PRODUCT_BUNDLE_IDENTIFIER = com.gedrestimators.lidarsketch; INFOPLIST_FILE = GEDRLiDARSketch/Info.plist; GENERATE_INFOPLIST_FILE = NO; TARGETED_DEVICE_FAMILY = 1; CODE_SIGN_STYLE = Automatic; ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon; CURRENT_PROJECT_VERSION = 2; MARKETING_VERSION = 0.2.0; LD_RUNPATH_SEARCH_PATHS = ("$(inherited)","@executable_path/Frameworks"); SWIFT_EMIT_LOC_STRINGS = YES; };`);
}
for (const kind of ['project','target']) object(kind+'-configs',`isa = XCConfigurationList; buildConfigurations = ${list(['Debug','Release'].map(c=>kind+':'+c))}; defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;`);
object('target',`isa = PBXNativeTarget; buildConfigurationList = ${id('target-configs')}; buildPhases = ${list(['sources','frameworks','resources'])}; buildRules = (); dependencies = (); name = GEDRLiDARSketch; productName = GEDRLiDARSketch; productReference = ${id('app')}; productType = "com.apple.product-type.application";`);
object('project',`isa = PBXProject; attributes = { LastUpgradeCheck = 1600; }; buildConfigurationList = ${id('project-configs')}; compatibilityVersion = "Xcode 14.0"; developmentRegion = en; hasScannedForEncodings = 0; knownRegions = (en,Base); mainGroup = ${id('main')}; productRefGroup = ${id('products')}; projectDirPath = ""; projectRoot = ""; targets = ${list(['target'])};`);
write('ios/GEDRLiDARSketch.xcodeproj/project.pbxproj',`// !$*UTF8*$!\n{ archiveVersion = 1; classes = {}; objectVersion = 56; objects = {\n${objects.join('\n')}\n}; rootObject = ${id('project')}; }\n`);
const reference=`<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="${id('target')}" BuildableName="GEDRLiDARSketch.app" BlueprintName="GEDRLiDARSketch" ReferencedContainer="container:GEDRLiDARSketch.xcodeproj"/>`;
write('ios/GEDRLiDARSketch.xcodeproj/xcshareddata/xcschemes/GEDRLiDARSketch.xcscheme',`<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="1600" version="1.3">
<BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">${reference}</BuildActionEntry></BuildActionEntries></BuildAction>
<TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES"><Testables/></TestAction>
<LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" allowLocationSimulation="YES"><BuildableProductRunnable runnableDebuggingMode="0">${reference}</BuildableProductRunnable></LaunchAction>
<ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES"><BuildableProductRunnable runnableDebuggingMode="0">${reference}</BuildableProductRunnable></ProfileAction>
<AnalyzeAction buildConfiguration="Debug"/><ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>`);
// Opaque, original vector-like app icon rendered directly to RGB PNG.
const size=1024, rows=Buffer.alloc(size*(size*3+1));
for(let y=0;y<size;y++)for(let x=0;x<size;x++) {
  const outer = ((x>=210&&x<=240)||(x>=784&&x<=814))&&y>=210&&y<=814 || ((y>=210&&y<=240)||(y>=784&&y<=814))&&x>=210&&x<=814;
  const inside = x>=490&&x<=520&&y>=240&&y<=660 || y>=490&&y<=520&&x>=520&&x<=784;
  const beam = Math.abs(x-y)<7&&x>290&&x<740;
  const color=outer||inside?[224,230,238]:beam?[88,164,213]:[18,41,71];
  const pos=y*(size*3+1)+1+x*3; color.forEach((v,i)=>rows[pos+i]=v);
}
function crc32(b) { let c=0xffffffff;for(const n of b){c^=n;for(let i=0;i<8;i++)c=(c>>>1)^((c&1)?0xedb88320:0);}return (c^0xffffffff)>>>0; }
function chunk(type,data) { const t=Buffer.from(type), len=Buffer.alloc(4),crc=Buffer.alloc(4);len.writeUInt32BE(data.length);crc.writeUInt32BE(crc32(Buffer.concat([t,data])));return Buffer.concat([len,t,data,crc]); }
const header=Buffer.alloc(13);header.writeUInt32BE(size,0);header.writeUInt32BE(size,4);header[8]=8;header[9]=2;
write('ios/GEDRLiDARSketch/Assets.xcassets/AppIcon.appiconset/AppIcon.png',Buffer.concat([Buffer.from([137,80,78,71,13,10,26,10]),chunk('IHDR',header),chunk('IDAT',zlib.deflateSync(rows)),chunk('IEND',Buffer.alloc(0))]));
write('ios/GEDRLiDARSketch/Assets.xcassets/Contents.json',JSON.stringify({info:{author:'xcode',version:1}},null,2));
write('ios/GEDRLiDARSketch/Assets.xcassets/AppIcon.appiconset/Contents.json',JSON.stringify({images:[{filename:'AppIcon.png',idiom:'universal',platform:'ios',size:'1024x1024'}],info:{author:'xcode',version:1}},null,2));
console.log(`Generated native project with ${sources.length} Swift source files and shared scheme.`);
