import 'package:code_assets/code_assets.dart';
import 'package:setup_hooks/src/target.dart';
import 'package:setup_hooks/src/tui_builder.dart';
import 'package:test/test.dart';

void main() {
  test('TuiBuilder is desktop-only', () {
    expect(
      TuiBuilder.supports(const Target(OS.linux, Architecture.x64)),
      isTrue,
    );
    expect(
      TuiBuilder.supports(const Target(OS.windows, Architecture.x64)),
      isTrue,
    );
    expect(
      TuiBuilder.supports(const Target(OS.macOS, Architecture.arm64)),
      isTrue,
    );
    expect(
      TuiBuilder.supports(const Target(OS.android, Architecture.arm64)),
      isFalse,
    );
    expect(
      TuiBuilder.supports(const Target(OS.iOS, Architecture.arm64)),
      isFalse,
    );
  });

  test('binary name is flclash-tui', () {
    expect(TuiBuilder.binaryName, 'flclash-tui');
  });

  test('compile arguments name the packaged slice, not the host', () {
    expect(
      TuiBuilder.compileArguments(
        const Target(OS.macOS, Architecture.x64),
        '/tmp/flclash-tui',
      ),
      [
        'compile',
        'exe',
        '--target-os',
        'macos',
        '--target-arch',
        'x64',
        'tool/tui.dart',
        '-o',
        '/tmp/flclash-tui',
      ],
    );
    expect(
      TuiBuilder.compileArguments(
        const Target(OS.macOS, Architecture.arm64),
        '/tmp/flclash-tui',
      ),
      containsAll(['--target-os', 'macos', '--target-arch', 'arm64']),
    );
  });

  test('an Intel TUI on Apple Silicon uses the x64 Dart SDK', () {
    expect(
      TuiBuilder.needsMacosX64Sdk(
        const Target(OS.macOS, Architecture.x64),
        Architecture.arm64,
      ),
      isTrue,
    );
    expect(
      TuiBuilder.needsMacosX64Sdk(
        const Target(OS.macOS, Architecture.arm64),
        Architecture.arm64,
      ),
      isFalse,
    );
    expect(
      TuiBuilder.needsMacosX64Sdk(
        const Target(OS.linux, Architecture.x64),
        Architecture.arm64,
      ),
      isFalse,
    );
  });

  test('the x64 Dart SDK URL follows the stable SDK version', () {
    expect(
      TuiBuilder.dartSdkVersion(
        '3.14.0 (stable) (Wed Nov 4 16:28:39 2026 -0800) on "macos_arm64"',
      ),
      '3.14.0',
    );
    expect(
      TuiBuilder.macosX64SdkZipUrl('3.14.0'),
      'https://storage.googleapis.com/dart-archive/channels/stable/release/'
      '3.14.0/sdk/dartsdk-macos-x64-release.zip',
    );
  });
}
