/// Local engagement layer: daily streak, XP/level and achievement badges.
///
/// Pure local state stored in settings.json — no cloud, no tracking.
abstract final class Engagement {
  static const List<String> orderedBadges = [
    'first_chat',
    'agent_tool',
    'memory_saved',
    'chat_10',
    'streak_3',
    'big_model',
    'api_server',
    'chat_50',
  ];

  static String badgeTitle(String id) => switch (id) {
    'first_chat' => 'İlk addım',
    'agent_tool' => 'Alət ustası',
    'memory_saved' => 'Yaddaş sahibi',
    'chat_10' => '10 mesaj',
    'streak_3' => '3 günlük seriya',
    'big_model' => 'Böyük model kəşfiyyatçısı',
    'api_server' => 'API server sahibi',
    'chat_50' => '50 mesaj',
    _ => id,
  };

  static String badgeDescription(String id) => switch (id) {
    'first_chat' => 'İlk mesajını göndərdin.',
    'agent_tool' => 'Agent rejimində real alət işlədin.',
    'memory_saved' => 'Yaddaşa ilk faktını əlavə etdin.',
    'chat_10' => '10 mesaj göndərdin.',
    'streak_3' => '3 gün ardıcıl istifadə etdin.',
    'big_model' => '30B+ MoE sinif modeli işlətdin.',
    'api_server' => 'Fastel API serverini yandırdın.',
    'chat_50' => '50 mesaj göndərdin.',
    _ => '',
  };

  static String badgeIcon(String id) => switch (id) {
    'first_chat' => '🚀',
    'agent_tool' => '🛠️',
    'memory_saved' => '🧠',
    'chat_10' => '💬',
    'streak_3' => '🔥',
    'big_model' => '🐘',
    'api_server' => '🔌',
    'chat_50' => '🏆',
    _ => '⭐',
  };

  static int levelForXp(int xp) => 1 + (xp ~/ 100);

  static int xpIntoLevel(int xp) => xp % 100;

  static String levelTitle(int level) => switch (level) {
    <= 1 => 'Yeni başlayan',
    2 => 'Kəşfiyyatçı',
    3 => 'Bilik axtarıcısı',
    4 => 'Fastel ustası',
    5 => 'Böyük usta',
    _ => 'Fastel legandası',
  };

  /// Returns the badge ids newly unlocked by this event (to show as toasts).
  static List<String> evaluate({
    required String event,
    required int totalUserMessages,
    required int streakDays,
    required Set<String> alreadyUnlocked,
  }) {
    final unlocked = <String>[];
    void check(String id, bool cond) {
      if (cond && !alreadyUnlocked.contains(id)) unlocked.add(id);
    }

    check('first_chat', totalUserMessages >= 1 || event == 'message');
    check('agent_tool', event == 'agent_tool');
    check('memory_saved', event == 'memory_saved');
    check('chat_10', totalUserMessages >= 10);
    check('streak_3', streakDays >= 3);
    check('big_model', event == 'big_model');
    check('api_server', event == 'api_server');
    check('chat_50', totalUserMessages >= 50);
    return unlocked;
  }

  /// Today's date as yyyy-mm-dd (local time).
  static String todayKey(DateTime now) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${now.year}-${two(now.month)}-${two(now.day)}';
  }

  /// Computes the new streak when the user sends a message today.
  /// Returns (newStreak, firstActivityToday).
  static (int, bool) updateStreak({
    required int currentStreak,
    required String lastActiveDate,
    required DateTime now,
  }) {
    final today = todayKey(now);
    if (lastActiveDate == today) return (currentStreak, false);
    final yesterday = todayKey(now.subtract(const Duration(days: 1)));
    if (lastActiveDate == yesterday) return (currentStreak + 1, true);
    return (1, true);
  }
}
