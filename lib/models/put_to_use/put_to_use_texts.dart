import 'learned_item.dart';

/// Learner-facing words for **Put it to use** (next steps plan NS-9 and
/// NS-10, docs/ui/library.md). The owner approves them before the switch
/// `learning.put_it_to_use` goes on in production.
abstract final class PutToUseTexts {
  static const title = 'Put it to use';
  static const subtitle = 'Use what you learned';
  static const intro =
      'Finished a course, certificate or degree, here or somewhere else, or nearly there? '
      'Find a job, get into school, get your licence, start a business, or find people who share your '
      'hobby. Official links, and what to do if a link doesn\'t work.';

  /// Learn's zero state and Library.
  static const learnLink = 'Already learned something? Put it to use →';
  static const datesTitle = 'Dates to remember';
  static const datesSubtitle =
      'A reminder before an application, the FAFSA or an exam';
  static const libraryRowSubtitle =
      'Use what you learned: jobs, school, licences, a business, your hobby.';

  // What I've learned.
  static const learnedTitle = "What I've learned";
  static const learnedIntro =
      'Tell us what you have finished or are close to finishing, here or anywhere '
      'else. We use it to put the right things first and to fill in your résumé if you ask. '
      "It's what you told us: it never counts toward readiness.";
  static const learnedSavedAccount =
      'Saved in your account. Only you can see it.';
  static const learnedSavedBrowser =
      'Saved in this browser only. Log in to keep it in your account.';
  static const learnedEmpty = 'Nothing here yet.';
  static const learnedAdd = 'Add something';
  static const learnedEdit = 'Edit';
  static const learnedDelete = 'Delete';
  static const learnedDeleteAsk = 'Delete this from your list?';
  static const learnedTitleLabel = 'What did you learn?';
  static const learnedTitleHint =
      'For example: CNA certificate, Excel course, Associate degree';
  static const learnedKindLabel = 'What kind is it?';
  static const learnedPlaceLabel = 'Where? (optional)';
  static const learnedPlaceHint =
      'For example: Valencia College, online, on the job';
  static const learnedWhenLabel = 'When did you finish? (optional)';
  static const learnedStatusLabel = 'Is it finished?';
  static const learnedSave = 'Save';
  static const learnedCancel = 'Cancel';
  static const learnedFailed = "That couldn't be saved. Try again.";
  static const learnedLimit =
      'Your list is full (50). Delete something to add more.';
  static const learnedMoveTitle = 'From before you logged in';
  static String learnedMoveBody(int n) => n == 1
      ? 'This browser has 1 item from before you logged in.'
      : 'This browser has $n items from before you logged in.';
  static const learnedMove = 'Move to my account';
  static String progressLine(int n) => switch (n) {
    0 => 'Add what you finished, here or anywhere, and put it to use.',
    1 => '1 thing you told us about. Put it to use.',
    _ => '$n things you told us about. Put it to use.',
  };
  static const learnedAddToResume = 'Add to my résumé';
  static const learnedAddedToResume =
      'Added to your résumé. Open it to check the wording.';
  static const learnedAlreadyOnResume = 'This is already on your résumé.';

  // Sections.
  static const toolsHere = 'In LearningApp';
  static const officialLinks = 'Official places to go';
  static const careersTitle = 'Careers and what they need';
  static const careersSubtitle =
      'Open a job to see schools, training and your state\'s licences for it.';
  static const resumeSubtitle =
      'Write it here and save it as PDF, Word or text. Kept in this browser only.';
  static const jobGuideTitle = 'Getting the job';
  static const jobGuideSubtitle =
      'Job-search tips with the evidence behind them, and interview practice.';
  static const peopleTitle = 'People';
  static const peopleSubtitle =
      'Help friends and family learn, and learn together.';

  // Talk it through with an AI.
  static const aiTitle = 'Talk it through with an AI';
  static const aiIntro =
      'Copy these words into any AI chat you like, then answer its questions. '
      'We send nothing: you copy it yourself, and you can change it first.';
  static const aiCopyPrompt = 'Copy the words';
  static const aiCopied = 'Copied. Paste them into the AI chat.';
  static const aiCopyFailed =
      "Couldn't copy. Select the words above and copy them yourself.";
  static const aiOpen = 'Open';
  static const aiCopyLink = 'Copy link';
  static const aiLinkCopied = 'Link copied.';
  static const aiAnyOther = 'Or use any other AI you like.';
  static const aiCareful =
      'AI can be wrong. Check anything about rules, money or deadlines on the official '
      'links here. Never paste your Social Security number, passwords or ID numbers. '
      'Each AI has its own rules, including age limits.';

  /// Some AI chats people can use, as examples. Not endorsements.
  static const aiExamples = [
    (name: 'ChatGPT', url: 'https://chatgpt.com/'),
    (name: 'Gemini', url: 'https://gemini.google.com/'),
    (name: 'Claude', url: 'https://claude.ai/'),
    (name: 'Microsoft Copilot', url: 'https://copilot.microsoft.com/'),
  ];

  /// The words to paste into an AI chat. Built on the device from what the
  /// learner told us; nothing is sent anywhere.
  static String aiPrompt({
    PutToUseDoor? door,
    List<LearnedItem> learned = const [],
  }) {
    final b = StringBuffer()..writeln("I'd like help planning my next step.");
    final items = learned.take(10).toList();
    if (items.isNotEmpty) {
      b
        ..writeln()
        ..writeln("What I've learned:");
      for (final i in items) {
        b.writeln('- ${i.title} (${i.summary})');
      }
    }
    b
      ..writeln()
      ..writeln('What I want: ${door?.goal ?? 'to put what I learned to use'}.')
      ..writeln()
      ..writeln(
        'Please ask me a few questions first, such as where I live, how much time I have each week '
        'and what I can spend. Then help me make a simple plan for the next month. '
        'For anything about rules, licences, money or deadlines, point me to official sources '
        '(such as .gov sites) and tell me what to check for myself. '
        'Use plain words and short steps.',
      );
    return b.toString().trim();
  }
}

/// The sections of Put it to use. Each has a page with what LearningApp
/// has for it, the checked official links of its directory topic, and the
/// AI hand-off.
enum PutToUseDoor {
  job(
    'job',
    '💼',
    'Get a job',
    'Your résumé, job-search tips, checklists, official job sites, training and apprenticeships.',
    'get a job using what I learned',
    topic: 'jobs',
    checklistType: 'career',
  ),
  school(
    'school',
    '🎓',
    'Get into school',
    'Tests to get in, finishing high school, schools and programs, paying for school, application checklists.',
    'get into a school, college or training program',
    topic: 'school',
    checklistType: 'academic_program',
  ),
  licence(
    'licence',
    '🪪',
    'Get your licence',
    'What to do after you pass the exam, your state\'s licensing boards, background checks and renewals.',
    'get my professional licence after passing the exam, and keep it current',
    topic: 'licences',
    checklistType: 'professional_license',
  ),
  business(
    'business',
    '🏪',
    'Start a business',
    'Register it, get a free tax number, free mentors near you, and scams to avoid.',
    'start a small business using what I learned',
    topic: 'business',
  ),
  hobby(
    'hobby',
    '⚽',
    'Your hobby or sport',
    'Leagues, clubs, classes, events and competitions, for fun or to compete.',
    'find people, clubs, leagues or events where I can practise and enjoy what I learned',
    topic: 'hobbies',
  ),
  help(
    'help',
    '🤝',
    'Help someone learn',
    'Teach friends and family what you know. Teaching it also helps you remember it.',
    'help friends or family learn what I learned',
  );

  const PutToUseDoor(
    this.id,
    this.emoji,
    this.title,
    this.subtitle,
    this.goal, {
    this.topic,
    this.checklistType,
  });

  final String id;
  final String emoji;
  final String title;
  final String subtitle;

  /// The end of "What I want: ..." in the AI prompt.
  final String goal;

  /// The pathway directory topic, or null.
  final String? topic;

  /// Which readiness checklists to suggest (a goal type's wire name), or null.
  final String? checklistType;

  /// The device key for this page's checklist ticks (as if it were a goal).
  String get checklistKey => 'put-it-to-use-$id';

  static PutToUseDoor? fromId(String id) {
    for (final d in values) {
      if (d.id == id) return d;
    }
    return null;
  }

  /// The order on the page: sections that fit what the learner told us come
  /// first, the rest keep their order.
  static List<PutToUseDoor> ordered(List<LearnedItem> learned) {
    final first = <PutToUseDoor>{};
    for (final i in learned) {
      switch (i.kind) {
        case LearnedKind.licence:
        case LearnedKind.exam:
          first.add(PutToUseDoor.licence);
          first.add(PutToUseDoor.job);
        case LearnedKind.certificate:
        case LearnedKind.degree:
        case LearnedKind.course:
        case LearnedKind.skill:
          first.add(PutToUseDoor.job);
        case LearnedKind.hobby:
          first.add(PutToUseDoor.hobby);
        case LearnedKind.other:
          break;
      }
    }
    return [
      for (final d in values)
        if (first.contains(d)) d,
      for (final d in values)
        if (!first.contains(d)) d,
    ];
  }
}
