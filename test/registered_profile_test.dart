import 'package:flutter_test/flutter_test.dart';
import 'package:rooh_voice/registered_profile.dart';
import 'package:rooh_voice/voice_client.dart';

void main() {
  group('registered profile values', () {
    test('royal entry requires an enabled authenticated royal or premium profile', () {
      final profile = <String, dynamic>{'id': 'r', 'registered': true,
        'registeredProfileType': 'royal', 'royalEntry': true};
      expect(Member.fromJson(profile).royalEntry, isTrue);
      expect(Member.fromJson({...profile, 'registeredProfileType': 'premium'}).royalEntry, isTrue);
      expect(Member.fromJson({...profile, 'registered': false}).royalEntry, isFalse);
      expect(Member.fromJson({...profile, 'registeredProfileType': 'protected'}).royalEntry, isFalse);
      expect(Member.fromJson({...profile, 'royalEntry': false}).royalEntry, isFalse);
      expect(Member.fromJson({...profile}..remove('royalEntry')).royalEntry, isFalse);
    });
    test('placeholder strings are never shown as profile text', () {
      expect(normalizeRegisteredProfileDisplayText('undefined'), isEmpty);
      expect(normalizeRegisteredProfileDisplayText(' NULL '), isEmpty);
      expect(
        normalizeRegisteredProfileDisplayText('متوفر مساءً'),
        'متوفر مساءً',
      );

      final member = Member.fromJson({
        'id': 'status-id',
        'name': 'NoStatus',
        'registered': true,
        'registeredProfileStatusText': 'undefined',
        'status': 'undefined',
      });
      expect(member.registeredProfileStatusText, isEmpty);
      expect(member.status, isEmpty);
    });

    test('only server-issued supported image paths resolve to profile image URLs', () {
      const imagePath =
          '/registered-profile-images/0123456789abcdef0123456789abcdef.jpg';
      expect(normalizeRegisteredProfileImagePath(imagePath), imagePath);
      const gifPath =
          '/registered-profile-images/abcdef0123456789abcdef0123456789.gif';
      expect(normalizeRegisteredProfileImagePath(gifPath), gifPath);
      expect(
        registeredProfileImageUrl(gifPath, 'https://voice.example'),
        'https://voice.example$gifPath',
      );
      expect(
        registeredProfileImageUrl(imagePath, 'https://voice.example:8081'),
        'https://voice.example:8081$imagePath',
      );
      expect(normalizeRegisteredProfileImagePath('/../../state.json'), isEmpty);
      expect(
        normalizeRegisteredProfileImagePath('https://evil.example/photo.jpg'),
        isEmpty,
      );
      expect(registeredProfileImageUrl(imagePath, 'file:///tmp/'), isEmpty);
      expect(registeredProfileImageMaxBytes, 2 * 1024 * 1024);
    });

    test(
      'optional profile details accept only supported gender/date values',
      () {
        expect(normalizeRegisteredProfileGender('ذكر'), 'ذكر');
        expect(normalizeRegisteredProfileGender('unknown'), 'غير محدد');
        expect(
          normalizeRegisteredProfileGender('ذكر', registered: false),
          isEmpty,
        );
        expect(normalizeRegisteredBirthday('2000-02-29'), '2000-02-29');
        expect(normalizeRegisteredBirthday('2001-02-29'), isEmpty);
        expect(normalizeRegisteredBirthday('1990-13-01'), isEmpty);
        expect(normalizeRegisteredBirthday('not-a-date'), isEmpty);
        expect(formatRegisteredBirthday('1990-11-07'), '07/11/1990');
        expect(
          registeredProfileAge('2000-01-01', today: DateTime(2026, 10, 28)),
          26,
        );
        expect(
          registeredProfileAge('2000-12-30', today: DateTime(2026, 10, 28)),
          25,
        );
        expect(normalizeRegisteredSocialStatus('متزوج'), 'متزوج');
        expect(normalizeRegisteredSocialStatus('unknown'), 'غير محدد');
        expect(
          normalizeRegisteredSocialStatus('متزوج', registered: false),
          isEmpty,
        );
      },
    );

    test('unknown registered type safely falls back to protected', () {
      expect(normalizeRegisteredProfileType('royal'), registeredProfileRoyal);
      expect(
        normalizeRegisteredProfileType('unknown'),
        registeredProfileProtected,
      );
      expect(
        normalizeRegisteredProfileType('royal', registered: false),
        isEmpty,
      );
    });

    test('only the 100 bundled royal background assets are addressable', () {
      expect(
        registeredBackgroundAssetPath(1),
        'assets/royal_backgrounds/r1.png',
      );
      expect(
        registeredBackgroundAssetPath(100),
        'assets/royal_backgrounds/r100.png',
      );
      expect(registeredBackgroundAssetPath(0), isNull);
      expect(registeredBackgroundAssetPath(101), isNull);
      expect(registeredBackgroundAssetPath('../private.png'), isNull);
      expect(showRegisteredAvatarInMemberList(registeredProfileRoyal), isTrue);
      expect(
        showRegisteredAvatarInMemberList(registeredProfileProtected),
        isFalse,
      );
    });

    test(
      'roster parsing keeps verified profile type separate from registered',
      () {
        final royal = Member.fromJson({
          'id': 'royal-id',
          'name': 'Royal',
          'registered': true,
          'registeredProfileType': 'royal',
          'registeredBackground': 45,
          'registeredProfileImage':
              '/registered-profile-images/0123456789abcdef0123456789abcdef.jpg',
          'registeredProfileCity': 'بغداد',
          'registeredProfileWork': 'مهندس',
          'registeredProfileInterests': 'قراءة، موسيقى',
          'registeredProfileGender': 'ذكر',
          'registeredProfileBirthday': '1990-11-07',
          'registeredProfileCountry': 'العراق',
          'registeredProfileBio': 'نبذة اختبارية',
          'registeredProfileStatusText': 'متوفر مساءً',
          'registeredProfileSocialStatus': 'أعزب',
          'avatar': 'avatar:2',
          'muted': true,
          'speaking': false,
        });
        expect(royal.registered, isTrue);
        expect(royal.registeredProfileType, registeredProfileRoyal);
        expect(royal.registeredBackground, 45);
        expect(royal.registeredProfileImage, isNotEmpty);
        expect(royal.registeredProfileCity, 'بغداد');
        expect(royal.registeredProfileWork, 'مهندس');
        expect(royal.registeredProfileInterests, 'قراءة، موسيقى');
        expect(royal.registeredProfileGender, 'ذكر');
        expect(royal.registeredProfileBirthday, '1990-11-07');
        expect(royal.registeredProfileCountry, 'العراق');
        expect(royal.registeredProfileBio, 'نبذة اختبارية');
        expect(royal.registeredProfileStatusText, 'متوفر مساءً');
        expect(royal.registeredProfileSocialStatus, 'أعزب');
        expect(royal.avatar, 'avatar:2');

        final ordinary = Member.fromJson({
          'id': 'ordinary-id',
          'name': 'Ordinary',
          'registered': true,
          'registeredProfileType': 'protected',
          'registeredBackground': 45,
          'registeredProfileImage':
              '/registered-profile-images/0123456789abcdef0123456789abcdef.jpg',
          'muted': true,
          'speaking': false,
        });
        expect(ordinary.registered, isTrue);
        expect(ordinary.registeredProfileType, registeredProfileProtected);
        expect(ordinary.registeredBackground, 0);
        expect(ordinary.registeredProfileImage, isNotEmpty);
      },
    );

    test('unregistered members cannot acquire a profile badge from JSON', () {
      final member = Member.fromJson({
        'id': 'guest-id',
        'name': 'Guest',
        'registered': false,
        'registeredProfileType': 'royal',
        'registeredBackground': 3,
        'registeredProfileImage':
            '/registered-profile-images/0123456789abcdef0123456789abcdef.jpg',
        'registeredProfileCity': 'من مدينة خاصة',
        'registeredProfileGender': 'ذكر',
        'registeredProfileCountry': 'العراق',
        'registeredProfileBio': 'هذه نبذة غير موثقة',
        'registeredProfileStatusText': 'حالة',
        'registeredProfileSocialStatus': 'متزوج',
        'muted': true,
        'speaking': false,
      });
      expect(member.registered, isFalse);
      expect(member.registeredProfileType, isEmpty);
      expect(member.registeredBackground, 0);
      expect(member.registeredProfileImage, isEmpty);
      expect(member.registeredProfileCity, isEmpty);
      expect(member.registeredProfileGender, isEmpty);
      expect(member.registeredProfileCountry, isEmpty);
      expect(member.registeredProfileBio, isEmpty);
      expect(member.registeredProfileStatusText, isEmpty);
      expect(member.registeredProfileSocialStatus, isEmpty);
    });
  });
}
