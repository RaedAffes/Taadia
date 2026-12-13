import 'package:flutter/services.dart';

/// Identity of the build that is actually running, read from the platform.
///
/// Google Play re-signs every uploaded bundle with the Play App Signing key,
/// so the certificate in effect on a Play-installed build is not the upload
/// keystore. Google sign-in is bound to that certificate, which makes it the
/// first thing worth knowing when sign-in fails only on Play.
class BuildInfo {
  const BuildInfo({
    this.packageName,
    this.versionName,
    this.versionCode,
    this.installer,
    this.signerSha1,
    this.signerSha256,
  });

  final String? packageName;
  final String? versionName;
  final int? versionCode;
  final String? installer;
  final String? signerSha1;
  final String? signerSha256;

  static const MethodChannel _channel = MethodChannel('ta3dia/build_info');

  /// Never throws: a build with no readable identity is still worth reporting.
  static Future<BuildInfo> load() async {
    try {
      final map = await _channel.invokeMapMethod<String, dynamic>('buildInfo');
      if (map == null) return const BuildInfo();
      return BuildInfo(
        packageName: map['packageName'] as String?,
        versionName: map['versionName'] as String?,
        versionCode: map['versionCode'] as int?,
        installer: map['installer'] as String?,
        signerSha1: map['signerSha1'] as String?,
        signerSha256: map['signerSha256'] as String?,
      );
    } catch (_) {
      return const BuildInfo();
    }
  }

  /// Lines appended to a failure report. Anything unreadable is reported as
  /// `?` rather than dropped, so a missing field is visible as a gap.
  List<String> toReportLines() => [
    'package: ${packageName ?? '?'}',
    'version: ${versionName ?? '?'} (${versionCode ?? '?'})',
    'installer: ${installer ?? '?'}',
    'signer sha1: ${signerSha1 ?? '?'}',
    'signer sha256: ${signerSha256 ?? '?'}',
  ];
}
