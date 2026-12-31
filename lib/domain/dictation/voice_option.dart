enum VoiceGender {
  female('Female'),
  male('Male'),
  unknown('Other');

  const VoiceGender(this.label);

  final String label;
}

/// An English voice installed on this device.
class VoiceOption {
  const VoiceOption({required this.id, required this.name, required this.accent, required this.gender, required this.platform});

  final String id;
  final String name;
  final String accent;
  final VoiceGender gender;

  /// What the speech plugin needs to select this voice.
  final Map<String, String> platform;

  String get label => '$name · $accent';
}

/// Turns the raw platform list into usable English voices, clearest first.
List<VoiceOption> englishVoices(List<Map<String, String>> raw) {
  final found = <(int, VoiceOption)>[];
  final seen = <String>{};
  final numbered = <String, int>{};
  final sorted = [...raw]..sort((a, b) => (a['name'] ?? '').compareTo(b['name'] ?? ''));
  for (final voice in sorted) {
    final name = voice['name'] ?? '', locale = (voice['locale'] ?? '').replaceAll('_', '-');
    if (name.isEmpty || !locale.toLowerCase().startsWith('en')) continue;
    // The game works offline, so skip voices that need a download or a connection.
    if (voice['network_required'] == '1' || (voice['features'] ?? '').contains('notInstalled')) continue;
    final short = name.split(' (').first.replaceFirst('Microsoft ', '').split(' Online').first.split(' - ').first.trim();
    if (_novelty.contains(short)) continue;
    final identifier = voice['identifier'] ?? '';
    final id = identifier.isEmpty ? '$name|$locale' : identifier;
    if (!seen.add(id)) continue;

    final gender = _genderOf(voice['gender'], name, short);
    final region = locale.split('-').last.toUpperCase();
    final accent = _accents[region] ?? 'English';
    // Android names are codes such as "en-us-x-tpd-local".
    final isCode = name.toLowerCase().startsWith('en-');
    final number = isCode ? numbered.update('$gender$accent', (n) => n + 1, ifAbsent: () => 1) : 0;
    final rank = _clearest.indexWhere(short.startsWith);
    found.add((
      rank < 0 ? _clearest.length : rank,
      VoiceOption(
        id: id,
        name: isCode ? 'Voice $number' : short,
        accent: accent,
        gender: gender,
        platform: {
          'name': name,
          'locale': voice['locale']!,
          if (identifier.isNotEmpty) 'identifier': identifier,
        },
      ),
    ));
  }
  found.sort((a, b) {
    final byRank = a.$1.compareTo(b.$1);
    return byRank != 0 ? byRank : a.$2.label.compareTo(b.$2.label);
  });
  return [for (final (_, voice) in found) voice];
}

VoiceGender _genderOf(String? reported, String name, String short) {
  if (reported == 'female') return VoiceGender.female;
  if (reported == 'male') return VoiceGender.male;
  final lower = name.toLowerCase();
  // "female" contains "male", so it is checked first.
  if (lower.contains('female')) return VoiceGender.female;
  if (RegExp(r'\bmale|_male').hasMatch(lower)) return VoiceGender.male;
  final code = RegExp(r'-x-([a-z]{3})').firstMatch(lower)?[1];
  if (_female.contains(short) || _androidFemale.contains(code)) return VoiceGender.female;
  if (_male.contains(short) || _androidMale.contains(code)) return VoiceGender.male;
  return VoiceGender.unknown;
}

const _clearest = [
  'Samantha', 'Aria', 'Jenny', 'Zira', 'Daniel', 'Guy', 'David', 'Karen', 'Rishi', 'Moira', 'Tessa', //
  'Google US English', 'Google UK English',
];

const _female = {
  'Samantha', 'Karen', 'Moira', 'Tessa', 'Flo', 'Sandy', 'Shelley', 'Tara', 'Aria', 'Jenny', 'Zira', 'Hazel', //
  'Susan', 'Heera', 'Catherine', 'Allison', 'Ava', 'Serena', 'Fiona', 'Veena', 'Victoria', 'Google US English',
};

const _male = {
  'Daniel', 'Rishi', 'Aman', 'Eddy', 'Reed', 'Rocko', 'Alex', 'Tom', 'Oliver', 'Arthur', 'Aaron', 'Gordon', //
  'Guy', 'David', 'Mark', 'George', 'Ravi', 'James',
};

/// Google's Android voices do not report a gender, so these codes are matched by hand.
const _androidFemale = {'sfg', 'iob', 'iog', 'tpc', 'tpf', 'gba', 'gbc', 'gbg', 'ena', 'enc', 'aua', 'auc'};
const _androidMale = {'iol', 'iom', 'tpd', 'gbb', 'gbd', 'rjs', 'end', 'ene', 'aub', 'aud'};

const _novelty = {
  'Albert', 'Bad News', 'Bahh', 'Bells', 'Boing', 'Bubbles', 'Cellos', 'Deranged', 'Fred', 'Good News', 'Grandma', //
  'Grandpa', 'Hysterical', 'Jester', 'Junior', 'Kathy', 'Organ', 'Pipe Organ', 'Princess', 'Ralph', 'Superstar',
  'Trinoids', 'Whisper', 'Wobble', 'Zarvox',
};

const _accents = {
  'US': 'American', 'GB': 'British', 'IN': 'Indian', 'AU': 'Australian', 'IE': 'Irish', 'ZA': 'South African', //
  'CA': 'Canadian', 'NZ': 'New Zealand', 'NG': 'Nigerian', 'KE': 'Kenyan', 'PH': 'Filipino', 'SG': 'Singaporean',
};
