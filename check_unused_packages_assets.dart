import 'dart:io';
import 'dart:async';
import 'package:logger/logger.dart';
import 'package:path/path.dart' as path;
import 'package:yaml/yaml.dart';

var logger = Logger(
  printer: PrettyPrinter(),
);


//اولا هتحط الملف دا ف جذر المشروع نفسه زي النيتف سبلاش سكرين كدا  بتاعك مش ف فزلدر الليب 
// 1-
// ستحتاج لإضافتهما إلى ملف pubspec.yaml:
// dev_dependencies:
//   path: ^1.8.0
//   yaml: ^3.1.0
// تم إضافة تبعيتين جديدتين: path و yaml للتعامل مع المسارات وملفات YAML بشكل أفضل
// 2-
// لتشغيل الأداة:
// - للبحث عن الحزم غير المستخدمة:                dart run check_unused_packages_assets.dartئ.dart --check-packages
// - للبحث عن الأصول غير المستخدمة:                dart run check_unused_packages_assets.dart --check-assets
      // - للبحث عن كليهما:                            dart run check_unused_packages_assets.dart --check-all
      // - للحصول على مخرجات أكثر تفصيلاً:              dart run check_unused_packages_assets.dart --check-assets --verbose
// - لعرض المساعدة والخيارات المتاحة:            dart run check_unused_packages_assets.dart --help

// 3 - للاستفادة بشكل كامل:
// 3 - عشان تستفاد بشكل كامل .. لازم تحذف المكتبه اللي مش مستخدمة عشان تقلل من حجم التطبيق بتاعك 
// - احذف الحزم والأصول غير المستخدمة لتقليل حجم التطبيق
// - قم بتشغيل الأمر flutter clean لحذف الملفات المؤقتة
// - قم بتشغيل الأمر flutter pub get لتحديث الحزم

Future<void> main(List<String> args) async {
  // تحليل وسائط سطر الأوامر
  final Map<String, dynamic> argParser = _parseArguments(args);

  final bool verbose = argParser['verbose'] as bool;
  final bool checkPackages = argParser['check-packages'] as bool;
  final bool checkAssets = argParser['check-assets'] as bool;
  final List<String> ignoreFolders = (argParser['ignore-folders'] as String).split(',');
  final List<String> assetExtensions = (argParser['asset-extensions'] as String).split(',');
  
  // العثور على مجلد المشروع
  final projectDir = Directory.current;
  printMethod('🔍 Scanning Flutter project for unused packages...', color: AnsiColor.brightBlue);
  printMethod('📂 Project directory: ${projectDir.path}', color: AnsiColor.cyan);
  
  // التحقق من وجود ملف pubspec.yaml وقراءته
  final pubspecFile = File(path.join(projectDir.path, 'pubspec.yaml'));
  if (!await pubspecFile.exists()) {
    printMethod("❌ pubspec.yaml not found in the current directory.", color: AnsiColor.red);
    return;
  }
  
  try {
    // تحليل ملف pubspec باستخدام حزمة yaml للتحليل بشكل أفضل
    final pubspecContent = await pubspecFile.readAsString();
    final pubspec = loadYaml(pubspecContent);
    
    // البحث عن الحزم غير المستخدمة
    if (checkPackages || (!checkPackages && !checkAssets)) {
      await _checkUnusedPackages(projectDir, pubspec, ignoreFolders, verbose);
    }
    
    // البحث عن الأصول غير المستخدمة
    if (checkAssets || (!checkPackages && !checkAssets)) {
      await _checkUnusedAssets(projectDir, pubspec, ignoreFolders, assetExtensions, verbose);
    }
    
  } catch (e) {
    printMethod("❌ Error analyzing pubspec.yaml: $e", color: AnsiColor.red);
  }
}

Map<String, Object> _parseArguments(List<String> args) {
  final result = {
    'verbose': false,
    'check-packages': false,
    'check-assets': false,
    'ignore-folders': 'build,ios,android,web,windows,macos,linux,.dart_tool,.git,test',
    'asset-extensions': 'png,jpg,jpeg,gif,svg,webp,bmp,json,mp3,mp4,wav,flac,mov,avi,pdf'
  };
  
  if (args.isEmpty) {
    result['check-packages'] = true;
    result['check-assets'] = true;
  }
  
  for (final arg in args) {
    if (arg == '--verbose' || arg == '-v') {
      result['verbose'] = true;
    } else if (arg == '--check-packages') {
      result['check-packages'] = true;
    } else if (arg == '--check-assets') {
      result['check-assets'] = true;
    } else if (arg == '--check-all') {
      result['check-packages'] = true;
      result['check-assets'] = true;
    } else if (arg.startsWith('--ignore-folders=')) {
      result['ignore-folders'] = arg.substring('--ignore-folders='.length);
    } else if (arg.startsWith('--asset-extensions=')) {
      result['asset-extensions'] = arg.substring('--asset-extensions='.length);
    } else if (arg == '--help' || arg == '-h') {
      _printMethodHelp();
      exit(0);
    }
  }
  
  return result;
}

void _printMethodHelp() {
   printMethod('''
Flutter Unused Package Checker

Usage: dart run check_unused_packages&assets.dart [options]

Options:
  --verbose, -v             Show detailed output during scanning
  --exclude-dev-deps        Exclude dev_dependencies from unused analysis
  --show-used               Also show used packages
  --ignore-folders=<list>   Comma-separated list of folders to ignore
                            Default: build,ios,android,web,windows,macos,linux,.dart_tool,.git
  --help, -h                Show this help text
''', color: AnsiColor.cyan);
}
// البحث عن الحزم غير المستخدمة
Future<void> _checkUnusedPackages(
  Directory projectDir,
  dynamic pubspec,
  List<String> ignoreFolders,
  bool verbose
) async {  printMethod('\n🔍 Finding unused packages...', color: AnsiColor.brightBlue);
  
  // Extract packages
  final Map<String, Set<String>> packageTypes = {
    'dependencies': {},
    'dev_dependencies': {},
  };
  
  // معالجة الاعتمادات العادية
  if (pubspec['dependencies'] != null) {
    packageTypes['dependencies'] = _extractPackageNames(pubspec['dependencies']);
  }
  
  // معالجة اعتمادات التطوير
  if (pubspec['dev_dependencies'] != null) {
    packageTypes['dev_dependencies'] = _extractPackageNames(pubspec['dev_dependencies']);
  }
  
  // دمج جميع الحزم
  final allPackages = <String>{};
  for (final type in packageTypes.values) {
    allPackages.addAll(type);
  }
  
  if (verbose) {
    printMethod('\n📦found ${allPackages.length} in pubspec.yaml file:', color: AnsiColor.cyan);
    for (final package in allPackages) {
      printMethod('  - $package', color: AnsiColor.white);
    }
  }
  
  // فحص ملفات المشروع للبحث عن عبارات الاستيراد
  final usedPackages = await _findUsedPackages(
    projectDir, 
    allPackages,
    ignoreFolders: ignoreFolders,
    verbose: verbose
  );
  
  // عرض النتائج
  _reportPackageResults(
    packageTypes, 
    usedPackages, 
    excludeDevDeps: false,
    showUsed: verbose,
  );
}

Set<String> _extractPackageNames(YamlMap dependencies) {
  final packageNames = <String>{};
  
  for (final entry in dependencies.entries) {
    final name = entry.key as String;
    // استبعاد Flutter SDK والتبعيات الخاصة بالمسار/git
    if (name != 'flutter' && name != 'flutter_test' && name != 'cupertino_icons') {
      packageNames.add(name);
    }
  }
  
  return packageNames;
}

Future<Set<String>> _findUsedPackages(
  Directory projectDir, 
  Set<String> allPackages,
  {required List<String> ignoreFolders, bool verbose = false}
) async {
  final usedPackages = <String>{};
  final usedByFiles = <String, Set<String>>{};
  int filesScanned = 0;
  
  // أولاً، إنشاء قائمة بجميع المجلدات التي يجب تجاهلها
  final foldersToIgnore = ignoreFolders
      .where((folder) => folder.isNotEmpty)
      .map((folder) => path.join(projectDir.path, folder))
      .toList();
  
  // الآن فحص جميع ملفات Dart
  await for (var entity in projectDir.list(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    
    // تخطي الملفات في المجلدات المتجاهلة
    bool shouldIgnore = false;
    for (final ignoredPath in foldersToIgnore) {
      if (entity.path.startsWith(ignoredPath)) {
        shouldIgnore = true;
        break;
      }
    }
    if (shouldIgnore) continue;
    
    filesScanned++;
    final content = await entity.readAsString();
    final fileName = path.basename(entity.path);
    
    // البحث عن عبارات الاستيراد ومراجع الحزم
    for (final package in allPackages) {
      // التحقق من الاستيرادات
      if (content.contains("import 'package:$package/") || 
          content.contains('import "package:$package/')) {
        usedPackages.add(package);
        usedByFiles.putIfAbsent(package, () => {}).add(fileName);
      } 
      // التحقق من توجيهات الجزء
      else if (content.contains("part 'package:$package/") || 
               content.contains('part "package:$package/')) {
        usedPackages.add(package);
        usedByFiles.putIfAbsent(package, () => {}).add(fileName);
      }
      // التحقق من التصديرات
      else if (content.contains("export 'package:$package/") || 
               content.contains('export "package:$package/')) {
        usedPackages.add(package);
        usedByFiles.putIfAbsent(package, () => {}).add(fileName);
      }
      // التحقق من الاستخدام الفعلي للحزمة (مثل Package.method())
      else if (RegExp(r'\b' + package + r'\.').hasMatch(content)) {
        usedPackages.add(package);
        usedByFiles.putIfAbsent(package, () => {}).add(fileName);
      }
    }
  }
  
  if (verbose) {
    printMethod('\n📄 تم فحص $filesScanned ملف Dart', color: AnsiColor.brightBlue);
    printMethod('📊 تم العثور على ${usedPackages.length} حزمة مستخدمة:', color: AnsiColor.cyan);
    for (final package in usedPackages) {
      final files = usedByFiles[package]?.join(', ') ?? 'غير معروف';
      printMethod('  - $package (مستخدمة في: $files)', color: AnsiColor.white);
    }
  }
  
  return usedPackages;
}

void _reportPackageResults(
  Map<String, Set<String>> packageTypes, 
  Set<String> usedPackages,
  {bool excludeDevDeps = false, bool showUsed = false}
) {
  final unusedDeps = packageTypes['dependencies']!.difference(usedPackages);
  final unusedDevDeps = packageTypes['dev_dependencies']!.difference(usedPackages);
    printMethod('\n📋 Package scan results:', color: AnsiColor.cyan);
  
  // Show unused dependencies
  if (unusedDeps.isEmpty) {
    printMethod('✅ All dependencies are used.', color: AnsiColor.green);
  } else {
    printMethod('⚠️ Found ${unusedDeps.length} unused dependencies:', color: AnsiColor.yellow);
    for (final package in unusedDeps) {
      printMethod('  - $package', color: AnsiColor.yellow);
    }
      String removeMessage = '''
${AnsiColor.brightGreen}💡 Suggestions:${AnsiColor.green}
   To permanently remove unused packages, delete these lines from pubspec.yaml:''';
    
    for (final package in unusedDeps) {
      removeMessage += '\n   - $package: ^x.x.x';
    }
    
    removeMessage += '\n\n   Then run: flutter pub get';
    printMethod(removeMessage);
  }
    // Show unused dev dependencies (optional)
  if (!excludeDevDeps) {
    if (unusedDevDeps.isEmpty) {
      printMethod('✅ All dev dependencies are used.', color: AnsiColor.green);
    } else {
      printMethod('ℹ️ Found ${unusedDevDeps.length} unused dev dependencies:', color: AnsiColor.blue);
      for (final package in unusedDevDeps) {
        printMethod('  - $package', color: AnsiColor.blue);
      }
      printMethod('\n${AnsiColor.brightGreen}💡 Note:${AnsiColor.green} Dev dependencies may not be directly imported in code but can be used for build processes.', color: AnsiColor.green);
    }
  }
  
  // عرض الحزم المستخدمة (اختياري)
  if (showUsed) {
    final usedDeps = packageTypes['dependencies']!.intersection(usedPackages);
    final usedDevDeps = packageTypes['dev_dependencies']!.intersection(usedPackages);
      printMethod('\n📦 Used packages:', color: AnsiColor.cyan);
    
    if (usedDeps.isNotEmpty) {
      printMethod('  Dependencies (${usedDeps.length}):', color: AnsiColor.green);
      for (final package in usedDeps) {
        printMethod('  - $package', color: AnsiColor.green);
      }
    }
    
    if (!excludeDevDeps && usedDevDeps.isNotEmpty) {
      printMethod('  Dev Dependencies (${usedDevDeps.length}):', color: AnsiColor.blue);
      for (final package in usedDevDeps) {
        printMethod('  - $package', color: AnsiColor.blue);
      }
    }
  }
}

// البحث عن الأصول غير المستخدمة
Future<void> _checkUnusedAssets(
  Directory projectDir,
  dynamic pubspec,
  List<String> ignoreFolders,
  List<String> assetExtensions,
  bool verbose
) async {  printMethod('\n🔍 Searching for unused assets...', color: AnsiColor.brightBlue);
  
  // 1. Read assets section from pubspec.yaml
  List<String> declaredAssets = [];
  Map<String, List<String>> assetsByFolder = {};
  
  try {
    // استخراج أقسام الأصول من ملف pubspec.yaml
    if (pubspec['flutter'] != null && pubspec['flutter']['assets'] != null) {
      var assets = pubspec['flutter']['assets'];
      for (var asset in assets) {
        String assetPath = asset.toString();
        
        if (assetPath.endsWith('/')) {
          // إذا كان مجلداً (مثل 'assets/')، نتحقق ما إذا كان موجوداً
          final assetDir = Directory(path.join(projectDir.path, assetPath));
          if (await assetDir.exists()) {
            List<String> folderAssets = [];
            
            // الحصول على جميع الملفات في هذا المجلد
            await for (var entity in assetDir.list(recursive: true)) {
              if (entity is File) {
                String relativePath = path.relative(entity.path, from: projectDir.path);
                relativePath = relativePath.replaceAll('\\', '/'); // تطبيع المسار
                
                String extension = path.extension(entity.path).toLowerCase();
                if (extension.startsWith('.')) {
                  extension = extension.substring(1);
                }
                
                if (assetExtensions.contains(extension)) {
                  folderAssets.add(relativePath);
                  declaredAssets.add(relativePath);
                }
              }
            }
            
            assetsByFolder[assetPath] = folderAssets;
          }
        } else {
          // ملف مباشر
          declaredAssets.add(assetPath);
          
          // استخدام المجلد كمفتاح
          String folder = path.dirname(assetPath);
          if (!folder.endsWith('/')) folder += '/';
          assetsByFolder.putIfAbsent(folder, () => []).add(assetPath);
        }
      }
    }
    
    if (verbose) {      printMethod('\n📁 Declared asset folders:', color: AnsiColor.cyan);
      for (var folder in assetsByFolder.keys) {
        printMethod('  - $folder (${assetsByFolder[folder]!.length} files)', color: AnsiColor.white);
      }
      
      printMethod('\n🖼️ Total declared assets: ${declaredAssets.length} files', color: AnsiColor.cyan);
    }
    
    // 2. البحث عن استخدامات الأصول في الكود
    Set<String> usedAssets = await _findUsedAssets(
      projectDir,
      declaredAssets,
      ignoreFolders,
      verbose
    );
    
    // 3. حساب الأصول غير المستخدمة
    Set<String> unusedAssets = declaredAssets.toSet().difference(usedAssets);
    
    // 4. عرض النتائج
    _reportAssetResults(unusedAssets, usedAssets, assetsByFolder, verbose , projectDir);
    
  } catch (e) {
    printMethod("❌ حدث خطأ أثناء فحص الأصول: $e", color: AnsiColor.red);
  }
}

Future<Set<String>> _findUsedAssets(
  Directory projectDir, 
  List<String> allAssets,
  List<String> ignoreFolders,
  bool verbose
) async {
  final usedAssets = <String>{};
  final assetUsageInfo = <String, Set<String>>{};
  int filesScanned = 0;
  
  // أولاً، إنشاء قائمة بجميع المجلدات التي يجب تجاهلها
  final foldersToIgnore = ignoreFolders
      .where((folder) => folder.isNotEmpty)
      .map((folder) => path.join(projectDir.path, folder))
      .toList();

  // فحص ملفات المشروع للبحث عن استخدامات الأصول
  await for (var entity in projectDir.list(recursive: true)) {
    if (entity is! File) continue;
    
    // تخطي الملفات في المجلدات المتجاهلة
    bool shouldIgnore = false;
    for (final ignoredPath in foldersToIgnore) {
      if (entity.path.startsWith(ignoredPath)) {
        shouldIgnore = true;
        break;
      }
    }
    if (shouldIgnore) continue;
    
    // فحص الملفات التي يمكن أن تحتوي على إشارات للأصول
    String extension = path.extension(entity.path).toLowerCase();
    if (['.dart', '.yaml', '.json', '.xml'].contains(extension)) {
      filesScanned++;
      final content = await entity.readAsString();
      final fileName = path.basename(entity.path);
      
      // البحث عن استخدامات الأصول
      for (final asset in allAssets) {
        // فحص مختلف أنماط استخدام الأصول
        
        // 1. البحث عن مسارات كاملة للأصول
        if (content.contains('"$asset"') || content.contains("'$asset'")) {
          usedAssets.add(asset);
          assetUsageInfo.putIfAbsent(asset, () => {}).add(fileName);
          continue;
        }
        
        // 2. البحث عن اسم الملف فقط (بدون المسار)
        String assetName = path.basename(asset);
        if (content.contains('"$assetName"') || content.contains("'$assetName'")) {
          usedAssets.add(asset);
          assetUsageInfo.putIfAbsent(asset, () => {}).add('$fileName (اسم الملف فقط)');
          continue;
        }
        
        // 3. البحث عن أنماط استخدام إضافية (Image.asset, rootBundle.load, etc.)
        List<String> assetPatterns = [
          'Image.asset(', 
          'AssetImage(', 
          'rootBundle.load(', 
          'rootBundle.loadString(',
          'DefaultAssetBundle.of(context).load(',
          'loadImageFromAsset(',
          'loadAudioFromAsset(',
          // يمكن إضافة المزيد من الأنماط هنا
        ];
        
        for (var pattern in assetPatterns) {
          if (content.contains('$pattern"$asset"') || content.contains("$pattern'$asset'") ||
              content.contains('$pattern"$assetName"') || content.contains("$pattern'$assetName'")) {
            usedAssets.add(asset);
            assetUsageInfo.putIfAbsent(asset, () => {}).add('$fileName ($pattern)');
            break;
          }
        }
        
        // 4. التحقق من استخدام الأصول في ملفات YAML/Dart بطرق أخرى
        if (extension == '.yaml' || extension == '.dart') {
          // استخراج اسم الملف بدون امتداد والتحقق
          String assetNameWithoutExtension = path.basenameWithoutExtension(asset);
          if (content.contains(assetNameWithoutExtension)) {
            // التحقق من أن هذا استخدام فعلي (وليس جزءاً من كلمة أخرى)
            RegExp regExp = RegExp(r'\b' + assetNameWithoutExtension + r'\b');
            if (regExp.hasMatch(content)) {
              usedAssets.add(asset);
              assetUsageInfo.putIfAbsent(asset, () => {}).add('$fileName (regex match)');
            }
          }
        }
      }
    }
  }
  
  if (verbose) {
    printMethod('\n📄 تم فحص $filesScanned ملف', color: AnsiColor.brightBlue);
    printMethod('🔍 تم العثور على ${usedAssets.length} أصل مستخدم من إجمالي ${allAssets.length}', color: AnsiColor.cyan);
    
    if (verbose && usedAssets.isNotEmpty) {
      printMethod('\n📊 الأصول المستخدمة ومواقع استخدامها:', color: AnsiColor.brightGreen);
      for (final asset in usedAssets) {
        final files = assetUsageInfo[asset]?.join(', ') ?? 'غير معروف';
        printMethod('  - $asset (مستخدم في: $files)', color: AnsiColor.white);
      }
    }
  }
  
  return usedAssets;
}

void _reportAssetResults(
  Set<String> unusedAssets,
  Set<String> usedAssets,
  Map<String, List<String>> assetsByFolder,
  bool verbose, dynamic projectDir
) {    printMethod('\n📋 Asset scan results:', color: AnsiColor.cyan);
  
  if (unusedAssets.isEmpty) {
    printMethod('✅ All declared assets are used in the application.', color: AnsiColor.green);
  } else {
    // Organize unused assets by folder
    Map<String, List<String>> unusedByFolder = {};
    
    for (var asset in unusedAssets) {
      String folderPath = '';
      
      // Find the folder this asset belongs to
      for (var folder in assetsByFolder.keys) {
        if (asset.startsWith(folder) || assetsByFolder[folder]!.contains(asset)) {
          folderPath = folder;
          break;
        }
      }
      
      // إذا لم يتم العثور على المجلد، استخدم المجلد الأصلي
      if (folderPath.isEmpty) {
        folderPath = path.dirname(asset);
        if (!folderPath.endsWith('/')) folderPath += '/';
      }
      
      unusedByFolder.putIfAbsent(folderPath, () => []).add(asset);
    }
      printMethod('⚠️ Found ${unusedAssets.length} unused assets:', color: AnsiColor.yellow);
    
    // Print unused assets organized by folder
    for (var folder in unusedByFolder.keys) {
      printMethod('  📁 $folder:', color: AnsiColor.brightYellow);
      
      for (var asset in unusedByFolder[folder]!) {
        // حساب حجم الملف إذا كان موجوداً
        try {
          final file = File(path.join(projectDir.path, asset));
          if (file.existsSync()) {
            final fileSize = file.lengthSync();
            String formattedSize = '';
            
            if (fileSize > 1024 * 1024) {
              formattedSize = '(${(fileSize / (1024 * 1024)).toStringAsFixed(2)} ميجابايت)';
            } else if (fileSize > 1024) {
              formattedSize = '(${(fileSize / 1024).toStringAsFixed(2)} Kilo Bytes)';
            } else {
              formattedSize = '($fileSize بايت)';
            }
            
            printMethod('    - ${path.basename(asset)} $formattedSize', color: AnsiColor.yellow);
          } else {
            printMethod('    - ${path.basename(asset)}', color: AnsiColor.yellow);
          }
        } catch (e) {
          printMethod('    - ${path.basename(asset)}', color: AnsiColor.yellow);
        }
      }
    }
    
    // حساب إجمالي الحجم المحتمل المراد توفيره
    int totalSize = 0;
    for (var asset in unusedAssets) {
      try { final file = File(path.join(projectDir.path, asset));
        if (file.existsSync()) {
          final fileSize = file.lengthSync();
          totalSize += fileSize;
        }
      } catch (e) {
        // تجاهل أخطاء الملفات غير الموجودة
      }
    }
    
    // عرض إجمالي الحجم المحتمل المراد توفيره
    String formattedTotalSize = '';
    if (totalSize > 1024 * 1024) {
      formattedTotalSize = '${(totalSize / (1024 * 1024)).toStringAsFixed(2)} ميجابايت';
    } else if (totalSize > 1024) {
      formattedTotalSize = '${(totalSize / 1024).toStringAsFixed(2)} Kilo Bytes';
    } else {
      formattedTotalSize = '$totalSize بايت';
    }
      printMethod('\n💡 Potential space savings of $formattedTotalSize by removing unused assets.', color: AnsiColor.brightGreen);
    
    String removeMessage = '''
${AnsiColor.brightGreen}💡 Suggestions:${AnsiColor.green}
   1. Delete unused files from their respective folders.
   2. Remember to update the "assets" section in pubspec.yaml if you use specific file references.
   3. Run the command: flutter clean && flutter pub get
   
   Note: Make sure these assets are not used indirectly or dynamically before deletion.''';
    
    printMethod(removeMessage);
  }
  
  // عرض معلومات إضافية إذا كان الوضع المفصل مفعلاً
  if (verbose) {
    // عرض إحصائيات الاستخدام
    double usagePercent = usedAssets.length / (usedAssets.length + unusedAssets.length) * 100;
      printMethod('\n📊 Asset usage statistics:', color: AnsiColor.cyan);
    printMethod('  - Used assets: ${usedAssets.length} (${usagePercent.toStringAsFixed(1)}%)', color: AnsiColor.green);
    printMethod('  - Unused assets: ${unusedAssets.length} (${(100 - usagePercent).toStringAsFixed(1)}%)', color: AnsiColor.yellow);
    printMethod('  - Total assets: ${usedAssets.length + unusedAssets.length}', color: AnsiColor.white);
  }
}

// فئة مساعدة لإخراج نص ملون في سطر الأوامر
class AnsiColor {
  static const String reset = '\x1B[0m';
  static const String black = '\x1B[30m';
  static const String red = '\x1B[31m';
  static const String green = '\x1B[32m';
  static const String yellow = '\x1B[33m';
  static const String blue = '\x1B[34m';
  static const String magenta = '\x1B[35m';
  static const String cyan = '\x1B[36m';
  static const String white = '\x1B[37m';
  static const String brightBlack = '\x1B[90m';
  static const String brightRed = '\x1B[91m';
  static const String brightGreen = '\x1B[92m';
  static const String brightYellow = '\x1B[93m';
  static const String brightBlue = '\x1B[94m';
  static const String brightMagenta = '\x1B[95m';
  static const String brightCyan = '\x1B[96m';
  static const String brightWhite = '\x1B[97m';
}

// Function to print with color support
void printMethod(String message, {String color = AnsiColor.white}) {
  if (Platform.isWindows) {
    // On Windows, colors might not work correctly in some consoles
    // So we print without colors
    logger.d(message);
  } else {
    logger.e('$color$message${AnsiColor.reset}');
  }


//   // بديل لـ printMethod من Flutter مع دعم الألوان
// void printMethod(String message, {String color = ''}) {
//   print('$color$message${AnsiColor.reset}');
// }
}