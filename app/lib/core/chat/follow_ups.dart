/// One-tap follow-up prompts shown under the latest assistant answer.
///
/// They keep the conversation moving (like a chat assistant that suggests the
/// next step) and let the user refine a weak answer without retyping the task.
typedef FollowUp = ({String label, String prompt});

List<FollowUp> buildFollowUps({
  required String question,
  required String answer,
}) {
  final q = question.toLowerCase();
  final a = answer.trim();

  if (a.contains('```')) {
    return const [
      (
        label: 'Kodu izah et',
        prompt: 'Yuxarıdakı kodu sadə dillə, qısa izah et.',
      ),
      (label: 'Test yaz', prompt: 'Yuxarıdakı kod üçün qısa test yaz.'),
      (
        label: 'Optimallaşdır',
        prompt: 'Yuxarıdakı kodu optimallaşdır və fərqi qısa izah et.',
      ),
    ];
  }

  final mathish = RegExp(
    r'(neçə|hesabla|hesablan|riyazi|\d+\s*[+\-×*/]\s*\d+|faiz)',
  ).hasMatch(q);
  if (mathish) {
    return const [
      (
        label: 'Addım-addım izah et',
        prompt: 'Bunu addım-addım izah et.',
      ),
      (
        label: 'Başqa misal',
        prompt: 'Oxşar başqa bir misal göstər və həll et.',
      ),
    ];
  }

  if (a.length < 220) {
    return const [
      (label: 'Daha ətraflı', prompt: 'Bunu bir az daha ətraflı izah et.'),
      (
        label: 'Nümunə ilə',
        prompt: 'Bunu konkret nümunə ilə göstər.',
      ),
      (label: 'Daha sadə', prompt: 'Bunu daha sadə dillə izah et.'),
    ];
  }

  return const [
    (label: 'Daha qısa', prompt: 'Bunu 2–3 cümlə ilə daha qısa yaz.'),
    (
      label: 'Əsas məqamlar',
      prompt: 'Əsas məqamları 3 bəndlə qısa yaz.',
    ),
    (label: 'Nümunə ilə', prompt: 'Bunu konkret nümunə ilə göstər.'),
  ];
}
