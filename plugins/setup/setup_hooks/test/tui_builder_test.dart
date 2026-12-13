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
}
