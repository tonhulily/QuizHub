import 'dart:convert';
import 'dart:io' as io;

import 'package:flutter_tools/src/base/file_system.dart';
import 'package:flutter_tools/src/cache.dart';
import 'package:flutter_tools/src/dart/pub.dart';
import 'package:flutter_tools/src/flutter_plugins.dart';
import 'package:flutter_tools/src/git.dart';
import 'package:flutter_tools/src/globals.dart' as globals;
import 'package:flutter_tools/src/project.dart';
import 'package:flutter_tools/src/version.dart';
import 'package:package_config/package_config.dart';
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

import '../../.qa-tools/sdk-3.47.9/flutter/packages/flutter_tools/test/src/context.dart';
import '../../.qa-tools/sdk-3.47.9/flutter/packages/flutter_tools/test/src/throwing_pub.dart';

void main() {
  testUsingContext('generate and verify all Android plugin metadata', () async {
    final repoRoot = io.Platform.environment['QUIZHUB_ROOT'] ?? io.Directory.current.path;
    final flutterRoot = io.Platform.environment['QUIZHUB_PLUGIN_SDK'] ??
        globals.fs.path.join(repoRoot, '.qa-tools/sdk-3.47.9/flutter');
    final sourcePath = io.Platform.environment['QUIZHUB_NATIVE_SOURCE'] ??
        globals.fs.path.join(repoRoot, 'qa-artifacts/2026-11-28-native-main/source');
    Cache.flutterRoot = flutterRoot;
    final project = FlutterProject.fromDirectory(
      globals.fs.directory(sourcePath),
    );
    await refreshPluginsList(project);
    await injectPlugins(project, releaseMode: false, androidPlatform: true);

    final metadata = jsonDecode(project.flutterPluginsDependenciesFile.readAsStringSync())
        as Map<String, dynamic>;
    final androidPlugins = (metadata['plugins'] as Map<String, dynamic>)['android'] as List<dynamic>;
    final byName = {
      for (final entry in androidPlugins.cast<Map<String, dynamic>>()) entry['name'] as String: entry,
    };
    const expected = <String>{
      'device_info_plus',
      'firebase_app_installations',
      'firebase_core',
      'firebase_messaging',
      'flutter_plugin_android_lifecycle',
      'flutter_secure_storage',
      'image_picker_android',
      'jni',
      'jni_flutter',
      'package_info_plus',
      'path_provider_android',
      'shared_preferences_android',
      'sqflite_android',
      'url_launcher_android',
      'video_player_android',
    };
    final actual = byName.keys.toSet();
    if (actual.difference(expected).isNotEmpty || expected.difference(actual).isNotEmpty) {
      throw StateError('Android plugins differ; missing=${expected.difference(actual)}, extra=${actual.difference(expected)}');
    }

    final packageConfig = await loadPackageConfig(project.packageConfig);
    final registrant = project.android.generatedPluginRegistrantFile.readAsStringSync();
    final graph = jsonDecode(globals.fs.file('${project.directory.path}/.dart_tool/package_graph.json').readAsStringSync())
        as Map<String, dynamic>;
    final graphPackages = {
      for (final package in (graph['packages'] as List<dynamic>).cast<Map<String, dynamic>>())
        package['name'] as String: package,
    };
    final reachable = <String>{};
    final pending = <String>[
      ...(graphPackages['quizhub']!['dependencies'] as List<dynamic>).cast<String>(),
      ...(graphPackages['quizhub']!['devDependencies'] as List<dynamic>).cast<String>(),
    ];
    while (pending.isNotEmpty) {
      final name = pending.removeLast();
      if (!reachable.add(name)) continue;
      pending.addAll((graphPackages[name]!['dependencies'] as List<dynamic>).cast<String>());
    }
    for (final name in reachable) {
      final root = packageConfig[name]!.root.toFilePath();
      final manifest = loadYaml(globals.fs.file('$root/pubspec.yaml').readAsStringSync()) as YamlMap;
      final plugin = manifest['flutter'] as YamlMap?;
      final pluginConfig = plugin?['plugin'] as YamlMap?;
      final platforms = pluginConfig?['platforms'] as YamlMap?;
      final android = platforms?['android'] as YamlMap?;
      final defaultPackage = android?['default_package'] as String?;
      if (defaultPackage != null && !byName.containsKey(defaultPackage)) {
        throw StateError('$name declares Android default package $defaultPackage, but it is absent');
      }
    }
    for (final entry in androidPlugins.cast<Map<String, dynamic>>()) {
      final name = entry['name'] as String;
      final metadataPath = (entry['path'] as String).replaceAll(RegExp(r'[/\\]+$'), '');
      final packagePath = packageConfig[name]!.root.toFilePath().replaceAll(RegExp(r'[/\\]+$'), '');
      if (metadataPath != packagePath) {
        throw StateError('$name metadata path mismatch: $metadataPath != $packagePath');
      }
      final manifest = loadYaml(globals.fs.file('$packagePath/pubspec.yaml').readAsStringSync()) as YamlMap;
      final android = (((manifest['flutter'] as YamlMap)['plugin'] as YamlMap)['platforms'] as YamlMap)['android'] as YamlMap?;
      final pluginClass = android?['pluginClass'] as String?;
      final pluginPackage = android?['package'] as String?;
      if (pluginClass != null && pluginPackage != null &&
          !registrant.contains('new $pluginPackage.$pluginClass()')) {
        throw StateError('Registrant missing $pluginPackage.$pluginClass for $name');
      }
    }
    print('Generated and verified all ${expected.length} Android plugin entries and package paths.');
  }, initializeFlutterRoot: false, overrides: <Type, Generator>{
    Pub: () => const ThrowingPub(),
    FlutterVersion: () => FlutterVersion(
      fs: globals.fs,
      git: Git(currentPlatform: globals.platform, runProcessWith: globals.processUtils),
      flutterRoot: Cache.flutterRoot!,
    ),
  });
}
