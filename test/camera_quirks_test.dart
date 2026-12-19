import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'package:rooh_voice/camera.dart';
import 'package:rooh_voice/camera_quirks.dart';

/* «اغلب هواتف ريلمي من يفتحون الكامرة تطلع سودة» و«اجهزة هونر او ريلمي نفس
 * مشكلة»: الترميز البرمجي وفحص الإطار الأسود لهواتف ريلمي/اوبو/هونر/هواوي
 * ومعالجات MediaTek/Kirin/Unisoc، والمشاهد يطلب ترميز ثاني إذا ما وصلته صورة. */
void main() {
  test('Realme, OPPO and MediaTek phones use software video', () {
    expect(
      CameraQuirks.needsSoftwareVideo({'brand': 'realme', 'hardware': 'qcom'}),
      isTrue,
    );
    expect(
      CameraQuirks.needsSoftwareVideo({'manufacturer': 'OPPO'}),
      isTrue,
    );
    expect(
      CameraQuirks.needsSoftwareVideo({
        'brand': 'Redmi',
        'hardware': 'mt6785',
      }),
      isTrue,
    );
    expect(
      CameraQuirks.needsSoftwareVideo({
        'brand': 'samsung',
        'socManufacturer': 'Mediatek',
        'socModel': 'MT6833',
      }),
      isTrue,
    );
  });

  test('other phones keep hardware video', () {
    expect(
      CameraQuirks.needsSoftwareVideo({
        'brand': 'samsung',
        'hardware': 'qcom',
        'socManufacturer': 'QTI',
        'socModel': 'SM8550',
      }),
      isFalse,
    );
    expect(
      CameraQuirks.needsSoftwareVideo({'brand': 'google', 'hardware': 'tensor'}),
      isFalse,
    );
    expect(CameraQuirks.needsSoftwareVideo(const {}), isFalse);
  });

  test('a fully black frame is detected but a dark room is not', () {
    Uint8List frame(int level) {
      final data = Uint8List(32 * 24 * 4);
      for (var i = 0; i < data.length; i += 4) {
        data[i] = level;
        data[i + 1] = level;
        data[i + 2] = level;
        data[i + 3] = 255;
      }
      return data;
    }

    expect(RoomCamera.looksBlack(frame(0)), isTrue);
    expect(RoomCamera.looksBlack(frame(10)), isTrue);
    final dark = frame(6);
    // غرفة مظلمة: ضجيج خفيف بالصورة.
    dark[400] = 40;
    expect(RoomCamera.looksBlack(dark), isFalse);
    expect(RoomCamera.looksBlack(frame(90)), isFalse);
  });

  test('quirky phones try the standard 30 fps profiles first', () {
    final first = RoomCamera.quirkyCaptureProfiles.first['video'] as Map;
    expect(first['frameRate'], 30);
    expect(RoomCamera.quirkyCaptureProfiles.length, greaterThan(1));
  });
  test('Honor, Huawei, Kirin and Unisoc phones use software video', () {
    expect(
      CameraQuirks.needsSoftwareVideo({'brand': 'HONOR', 'hardware': 'qcom'}),
      isTrue,
    );
    expect(
      CameraQuirks.needsSoftwareVideo({'manufacturer': 'HUAWEI'}),
      isTrue,
    );
    expect(
      CameraQuirks.needsSoftwareVideo({'brand': 'xx', 'hardware': 'kirin970'}),
      isTrue,
    );
    expect(
      CameraQuirks.needsSoftwareVideo({'brand': 'xx', 'hardware': 'hi3660'}),
      isTrue,
    );
    expect(
      CameraQuirks.needsSoftwareVideo({'brand': 'xx', 'board': 'ums512'}),
      isTrue,
    );
    expect(
      CameraQuirks.needsSoftwareVideo({'brand': 'xx', 'board': 's9863a1h10'}),
      isTrue,
    );
    expect(
      CameraQuirks.needsSoftwareVideo({
        'brand': 'xx',
        'socManufacturer': 'Unisoc',
        'socModel': 'T606',
      }),
      isTrue,
    );
  });

  test('quirky phones keep H264 on hardware as a second path', () {
    final options = CameraQuirks.softwareVideoOptions;
    expect(options['forceSWCodec'], isFalse);
    expect(options['forceSWCodecList'], containsAll(<String>['VP8', 'VP9']));
    expect(options['forceSWCodecList'], isNot(contains('H264')));
  });

  const offer =
      'v=0\r\n'
      'o=- 1 2 IN IP4 127.0.0.1\r\n'
      's=-\r\n'
      'm=video 9 UDP/TLS/RTP/SAVPF 96 97 98 99 100 101 102\r\n'
      'a=rtpmap:96 VP8/90000\r\n'
      'a=rtpmap:97 rtx/90000\r\n'
      'a=fmtp:97 apt=96\r\n'
      'a=rtpmap:98 VP9/90000\r\n'
      'a=rtpmap:99 rtx/90000\r\n'
      'a=fmtp:99 apt=98\r\n'
      'a=rtpmap:100 H264/90000\r\n'
      'a=fmtp:100 level-asymmetry-allowed=1;packetization-mode=1\r\n'
      'a=rtpmap:101 rtx/90000\r\n'
      'a=fmtp:101 apt=100\r\n'
      'a=rtpmap:102 red/90000\r\n';

  String videoLine(String sdp) =>
      sdp.split('\r\n').firstWhere((line) => line.startsWith('m=video'));

  test('the viewer can move H264 or VP9 to the front of the offer', () {
    expect(
      videoLine(CameraQuirks.preferVideoCodec(offer, 'H264')),
      'm=video 9 UDP/TLS/RTP/SAVPF 100 101 96 97 98 99 102',
    );
    expect(
      videoLine(CameraQuirks.preferVideoCodec(offer, 'vp9')),
      'm=video 9 UDP/TLS/RTP/SAVPF 98 99 96 97 100 101 102',
    );
    // ترميز مو موجود أو فارغ = بلا تغيير.
    expect(CameraQuirks.preferVideoCodec(offer, 'AV1'), offer);
    expect(CameraQuirks.preferVideoCodec(offer, ''), offer);
    // باقي السطور ما تتغير.
    final changed = CameraQuirks.preferVideoCodec(offer, 'H264');
    expect(changed.split('\r\n').length, offer.split('\r\n').length);
    expect(changed, contains('a=fmtp:101 apt=100'));
  });

  test('the codec ladder starts from the default codec', () {
    expect(CameraQuirks.watchCodecLadder.first, '');
    expect(CameraQuirks.watchCodecLadder, containsAll(<String>['H264', 'VP9']));
  });

  test('incoming video stats are read for the viewer watchdog', () {
    final reports = <StatsReport>[
      StatsReport('T1', 'transport', 0, {'bytesReceived': 900}),
      StatsReport('IT01V', 'inbound-rtp', 0, {
        'kind': 'video',
        'framesDecoded': 0,
        'bytesReceived': 12000,
        'decoderImplementation': 'c2.mtk.vp8.decoder',
        'codecId': 'CIT01_96',
      }),
      StatsReport('CIT01_96', 'codec', 0, {'mimeType': 'video/VP8'}),
    ];
    final stats = RoomCamera.videoStatsFrom(reports, inbound: true);
    expect(stats, isNotNull);
    expect(stats!.frames, 0);
    expect(stats.bytes, 12000);
    expect(stats.codec, 'VP8');
    expect(stats.implementation, 'c2.mtk.vp8.decoder');
    expect(RoomCamera.videoStatsFrom(reports, inbound: false), isNull);

    final sent = RoomCamera.videoStatsFrom([
      StatsReport('OT01V', 'outbound-rtp', 0, {
        'mediaType': 'video',
        'framesEncoded': '240',
        'bytesSent': 50000,
        'encoderImplementation': 'libvpx',
      }),
    ], inbound: false);
    expect(sent!.frames, 240);
    expect(sent.implementation, 'libvpx');

    // بلا عدد إطارات = ما نعرف، ما نعيد الاتصال على صورة يمكن شغّالة.
    expect(
      RoomCamera.videoStatsFrom([
        StatsReport('IT02V', 'inbound-rtp', 0, {'kind': 'video'}),
      ], inbound: true),
      isNull,
    );
  });

  test('a camera can be opened by its number', () {
    final video = RoomCamera.cameraDeviceProfile('2')['video'] as Map;
    expect(video['deviceId'], '2');
    expect((video['optional'] as List).first, {'sourceId': '2'});
  });
}
