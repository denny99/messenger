import 'package:fluffychat/contacts/birthday.dart';
import 'package:fluffychat/contacts/contact_book.dart';
import 'package:fluffychat/contacts/contact_index.dart';
import 'package:flutter_test/flutter_test.dart';

ContactPerson _person(ContactBirthday? birthday) => ContactPerson.fromEntry(
  ContactBookEntry(
    id: '1',
    displayName: 'Anna',
    phones: const [],
    emails: const [],
    birthday: birthday,
  ),
);

void main() {
  group('ContactBirthday.fromMap', () {
    test('Monat und Tag, Jahr optional', () {
      expect(
        ContactBirthday.fromMap({'month': 3, 'day': 14}),
        const ContactBirthday(month: 3, day: 14),
      );
      expect(
        ContactBirthday.fromMap({'month': 3, 'day': 14, 'year': 1990}),
        const ContactBirthday(month: 3, day: 14, year: 1990),
      );
    });

    test('Unsinn ergibt null', () {
      expect(ContactBirthday.fromMap(null), isNull);
      expect(ContactBirthday.fromMap('3-14'), isNull);
      expect(ContactBirthday.fromMap({'month': 3}), isNull);
      expect(ContactBirthday.fromMap({'month': 13, 'day': 1}), isNull);
      expect(ContactBirthday.fromMap({'month': 4, 'day': 31}), isNull);
      expect(ContactBirthday.fromMap({'month': 2, 'day': 30}), isNull);
      expect(ContactBirthday.fromMap({'month': 2, 'day': 29}), isNotNull);
    });
  });

  group('ContactBirthday.isOn', () {
    const birthday = ContactBirthday(month: 12, day: 16);

    test('gleicher Monat und Tag, Uhrzeit und Jahr egal', () {
      expect(birthday.isOn(DateTime(2026, 12, 16)), isTrue);
      expect(birthday.isOn(DateTime(2030, 12, 16, 23, 59)), isTrue);
      expect(birthday.isOn(DateTime(2026, 12, 15)), isFalse);
      expect(birthday.isOn(DateTime(2026, 11, 16)), isFalse);
    });

    test('ohne Jahr wie mit Jahr', () {
      const withYear = ContactBirthday(month: 12, day: 16, year: 1985);
      expect(withYear.isOn(DateTime(2026, 12, 16)), isTrue);
    });

    test('29. Februar: im Schaltjahr am 29., sonst am 28. Februar', () {
      const leap = ContactBirthday(month: 2, day: 29);
      // Schaltjahre
      expect(leap.isOn(DateTime(2028, 2, 29)), isTrue);
      expect(leap.isOn(DateTime(2028, 2, 28)), isFalse);
      expect(leap.isOn(DateTime(2000, 2, 29)), isTrue);
      // keine Schaltjahre (auch 2100: durch 100, nicht durch 400 teilbar)
      expect(leap.isOn(DateTime(2027, 2, 28)), isTrue);
      expect(leap.isOn(DateTime(2027, 3, 1)), isFalse);
      expect(leap.isOn(DateTime(2100, 2, 28)), isTrue);
    });

    test('28. Februar bleibt der 28.', () {
      const feb28 = ContactBirthday(month: 2, day: 28);
      expect(feb28.isOn(DateTime(2027, 2, 28)), isTrue);
      expect(feb28.isOn(DateTime(2028, 2, 28)), isTrue);
    });
  });

  test('ContactPerson.hasBirthdayToday', () {
    final now = DateTime(2026, 12, 16, 9);
    expect(
      _person(const ContactBirthday(month: 12, day: 16)).hasBirthdayToday(now),
      isTrue,
    );
    expect(
      _person(const ContactBirthday(month: 1, day: 2)).hasBirthdayToday(now),
      isFalse,
    );
    expect(_person(null).hasBirthdayToday(now), isFalse);
  });
}
