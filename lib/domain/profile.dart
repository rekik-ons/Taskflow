import 'dart:convert';

const sections = {
  'stats':'Task counts', 'chart':'Weekly chart', 'upcoming':'Upcoming deadlines',
  'important':'Important', 'recent':'Recently added',
};

class Profile {
  const Profile({this.name = '',this.accent = 0,this.hidden = const {},
    this.welcome = true, this.motion = true, this.celebrate = true});
  final String name;
  final int accent;
  final Set<String> hidden;
  final bool welcome, motion, celebrate;

  Profile dismissWelcome() => Profile(name:name,accent:accent,hidden:hidden,
      motion:motion,celebrate:celebrate,welcome:false);

  String encode() => jsonEncode({'name':name,'accent':accent,'hidden':hidden.toList(),
    'welcome':welcome,'motion':motion,'celebrate':celebrate});

  factory Profile.read(String? raw) {
    if (raw == null) return const Profile();
    final data = jsonDecode(raw) as Map;
    final accent = data['accent'] as int;
    final name = (data['name'] as String).trim();
    if (accent < 0 || accent >= 5 || name.length > 256) {
      throw const FormatException('Invalid profile');
    }
    return Profile(name:name,accent:accent,
      hidden:(data['hidden'] as List).cast<String>().where(sections.containsKey).toSet(),
      welcome:data['welcome'] == true,motion:data['motion'] != false,
      celebrate:data['celebrate'] != false);
  }
}
