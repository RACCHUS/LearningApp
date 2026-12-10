import 'package:learning_pwa/models/governance/site_feature_keys.dart';
import 'package:learning_pwa/models/help_topic.dart';

const helpTopics = <HelpTopic>[
  HelpTopic(
    id: 'start-with-pictures',
    category: HelpCategory.gettingStarted,
    title: 'Learn with pictures and sound',
    summary: 'Learn to read and write with pictures and spoken instructions.',
    body:
        'On Learn home, find the box that says Learn with pictures and sound. Tap the big picture of the book. Then tap the grown-ups or the children, and you are in. The speaker button next to the book says these steps out loud without opening anything.',
    keywords: ['picture help', 'cannot read', 'spoken learning', 'literacy', 'start', 'adult', 'kids'],
    actionLabel: 'Open Learn Home',
    actionRoute: '/learn',
  ),
  HelpTopic(
    id: 'choose-adult-kids',
    category: HelpCategory.gettingStarted,
    title: 'Choose a grown-up or a child',
    summary: 'Choose who is learning: a grown-up or a child.',
    body:
        'After you tap the big book picture on Learn home, the app asks who is learning. Tap the tall figures for a grown-up or the short figures for a child; one tap goes straight in. To change it later, open the menu (three dots) at the top of the pictures screen and choose Change who is learning. On the child path a grown-up types a number first.',
    keywords: ['adult', 'youth', 'kids', 'child', 'grown-up', 'track', 'choose', 'pictures'],
    actionLabel: 'Open Learn Home',
    actionRoute: '/learn',
  ),
  HelpTopic(
    id: 'watch-how-pictures',
    category: HelpCategory.gettingStarted,
    title: 'Watch how the pictures work',
    summary: 'A short show of a hand using the pictures, with the voice.',
    body:
        'On the screen that asks who is learning, tap Watch how under the two pictures. A hand shows each tap for about half a minute, and the voice says what each screen says. Tap Skip at the top to stop it, or the speaker to turn the voice off. At the end, tap My turn to start or Watch again to see it again. Later, it is in the menu (three dots) at the top of the pictures screen; on the child path a grown-up types a number first.',
    keywords: ['watch', 'demo', 'show me', 'video', 'how it works', 'pictures', 'first time'],
  ),
  HelpTopic(
    id: 'hear-pause-replay',
    category: HelpCategory.gettingStarted,
    title: 'Hear, pause, and replay',
    summary: 'Listen to instructions and control the sound.',
    body:
        'Tap the speaker to hear instructions. Use the playback controls to Pause, Resume, Restart, or Stop. Restart repeats the full instruction. If your device cannot resume at the exact word, playback may start again.',
    // Not 'resume': people typing it are mostly looking for a résumé (Use
    // what you learned); the body still finds this topic for it.
    keywords: ['listen', 'speaker', 'audio', 'pause', 'replay', 'restart', 'stop'],
  ),
  HelpTopic(
    id: 'letters-and-pictures',
    category: HelpCategory.studying,
    title: 'Letters and pictures',
    summary: 'Hear letter sounds, choose matching pictures, and practice writing.',
    body:
        'On the pictures screen, tap the Aa picture (Letters). Listen to the sound, then tap the picture that starts with it. Use the arrows to go to the letter before or the next letter. The pencil button switches to writing the letter with your finger.',
    keywords: ['letters', 'phonics', 'alphabet', 'sounds', 'writing', 'tracing', 'literacy'],
    actionLabel: 'Open Learn Home',
    actionRoute: '/learn',
  ),
  HelpTopic(
    id: 'life-skills-pictures',
    category: HelpCategory.studying,
    title: 'Learn everyday skills',
    summary: 'Use pictures to explore safety, money, and important life tasks.',
    body:
        'On the pictures screen, tap More, then Life skills. Tap a picture for a topic such as road signs, food safety, medicine labels, or money. Use its speaker to hear guidance; the back arrow returns to the pictures.',
    keywords: ['picture lessons', 'life topics', 'money', 'safety', 'road signs', 'health', 'everyday'],
    actionLabel: 'Open Learn Home',
    actionRoute: '/learn',
  ),
  // Linked from the Learn zero state (docs/ui/learn.md §5.1A). It replaces
  // the feature tour that F1 removed and never opens by itself.
  HelpTopic(
    id: 'how-learning-works',
    category: HelpCategory.gettingStarted,
    title: 'How learning works here',
    summary: 'Choose a goal, learn a little at a time, review, and see honestly what you know.',
    body:
        '1. Choose what to learn. Pick an exam, certification, course or subject in Library. If you are not sure, tap Help me figure it out on Learn.\n\n'
        '2. Do the next step. Learn always shows one next step: a lesson to read or practice questions to answer. You can also open any lesson yourself; nothing is locked just to slow you down.\n\n'
        '3. Try to answer from memory. Practice questions check what you can recall, not just what looks familiar. Trying first is harder, and it is what makes learning stick. You see feedback straight after.\n\n'
        '4. Review a little, often. The app schedules short reviews for things you are likely to start forgetting. Learn shows how many are ready. Reviews are never marked overdue.\n\n'
        '5. See what you really know. Progress shows two separate things: how much material you have worked through, and how well you remember it. Finishing a course does not count as knowing it. Where a goal has a short check, it shows which topics still need work.',
    keywords: ['how it works', 'tutorial', 'new', 'getting started', 'how to learn', 'tour', 'guide', 'explain'],
    actionLabel: 'Open Library',
    actionRoute: '/library',
  ),
  HelpTopic(
    id: 'find-learning',
    category: HelpCategory.gettingStarted,
    title: 'Find something to learn',
    summary: 'Browse exams, certifications, courses, subjects, and other learning targets.',
    body:
        'Open Library to search or browse what is available. When you choose something, the app creates a learning context and Learn will show what to do next.',
    keywords: ['start', 'course', 'exam', 'certification', 'subject', 'library', 'browse'],
    actionLabel: 'Open Library',
    actionRoute: '/library',
  ),
  HelpTopic(
    id: 'learning-paths',
    category: HelpCategory.gettingStarted,
    title: 'How learning paths work',
    summary: 'Understand goals, paths, courses, lessons, and learning contexts.',
    body:
        'A learning context is simply what you are focused on right now. It can point to a goal, path, course, lesson, or study set. You can switch contexts without losing progress.',
    keywords: ['path', 'context', 'goal', 'course', 'lesson', 'switch'],
    actionLabel: 'Open Library',
    actionRoute: '/library',
  ),
  HelpTopic(
    id: 'experimental-label',
    category: HelpCategory.gettingStarted,
    title: 'What "Experimental" means',
    summary: 'A feature you can use that we are still checking.',
    body:
        'Experimental means the feature works, but we have not finished checking how well it works or how much it helps people learn. It may change. Anything marked Experimental is optional. We remove the label when the checks are done.',
    keywords: ['experimental', 'beta', 'label', 'trial', 'unfinished', 'fast', 'quick overview'],
  ),
  HelpTopic(
    id: 'study-timer-breaks',
    category: HelpCategory.studying,
    title: 'Study timer & breaks',
    summary: 'Use the optional timer and break prompts during study sessions.',
    body:
        'The study timer is optional. Start studying first, then use the timer control when you want a structured focus block. Break prompts can help pace longer sessions without changing what you are learning.',
    keywords: ['timer', 'pomodoro', 'break', 'focus block', 'countdown', '25 minutes'],
  ),
  HelpTopic(
    id: 'focus-mode',
    category: HelpCategory.studying,
    title: 'Focus mode',
    summary: 'Hide nonessential study chrome when you want fewer distractions.',
    body:
        'Focus mode is available from supported study screens. It reduces visible controls while keeping the current learning activity and progress available.',
    keywords: ['focus', 'distraction', 'fullscreen', 'study mode', 'hide controls'],
  ),
  HelpTopic(
    id: 'study-batch-size',
    category: HelpCategory.studying,
    title: 'Cards per study session',
    summary: 'Choose how many cards appear in a study batch.',
    body:
        'Cards per study session is a device setting. Use a smaller batch for short sessions or increase it when you want a longer run.',
    keywords: ['cards', 'batch', 'batch size', 'session size', 'flashcards'],
    actionLabel: 'Open Settings',
    actionRoute: '/settings',
  ),
  HelpTopic(
    id: 'recall-before-reveal',
    category: HelpCategory.studying,
    title: 'Recall before reveal',
    summary: 'Prompt yourself to remember an answer before seeing it.',
    body:
        'Recall before reveal encourages active retrieval instead of passive reading. You can turn it on or off in Settings.',
    keywords: ['recall', 'reveal', 'memory', 'active retrieval', 'answer'],
    actionLabel: 'Open Settings',
    actionRoute: '/settings',
  ),
  HelpTopic(
    id: 'words',
    category: HelpCategory.practiceAndExams,
    title: 'Words (spelling lists)',
    summary: 'Practice spelling with your own word lists.',
    body:
        'Open Library and choose Words to make spelling lists and practice them. Words stays next to the search box while you search, and searching for "words" or "spelling" also shows it.',
    keywords: ['words', 'spelling', 'spell', 'word list', 'vocabulary'],
    actionLabel: 'Open Words',
    actionRoute: '/words',
  ),
  HelpTopic(
    id: 'flashcards',
    category: HelpCategory.practiceAndExams,
    title: 'Flashcards',
    summary: 'Practice terms and concepts with active recall.',
    body:
        'Flashcards are repeatable practice. Use them to recall the answer before revealing it, then continue reviewing as items become due again.',
    keywords: ['flashcard', 'cards', 'terms', 'definitions', 'practice'],
  ),
  HelpTopic(
    id: 'practice-questions',
    category: HelpCategory.practiceAndExams,
    title: 'Practice questions',
    summary: 'Use questions for retrieval practice and immediate feedback.',
    body:
        'Practice questions help you test what you can retrieve, not just what looks familiar. Feedback appears after answering so you can correct mistakes immediately.',
    keywords: ['quiz', 'question', 'mcq', 'practice', 'feedback'],
  ),
  HelpTopic(
    id: 'mock-exams',
    category: HelpCategory.practiceAndExams,
    title: 'Mock exams',
    summary: 'Use exam-style practice when a learning target provides it.',
    body:
        'Mock exams are for exam-like practice rather than first-run setup. Open the relevant exam or course in Library to see the assessment options available for that target.',
    keywords: ['mock exam', 'practice test', 'exam mode', 'assessment', 'test'],
    actionLabel: 'Open Library',
    actionRoute: '/library',
  ),
  HelpTopic(
    id: 'completion-retention',
    category: HelpCategory.progress,
    title: 'Completion vs retention',
    summary: 'Completion and retention answer different questions.',
    body:
        'Completion shows how much material you have worked through. Retention reflects retrieval history for concepts. Finishing a course does not mean every concept is equally well retained.',
    keywords: ['retention', 'mastery', 'progress', 'completion', 'knowledge', 'remember'],
    actionLabel: 'Open Progress',
    actionRoute: '/progress',
  ),
  HelpTopic(
    id: 'daily-study-goal',
    category: HelpCategory.goalsAndMotivation,
    title: 'Daily study goal',
    summary: 'Set an optional daily time goal after you decide it is useful.',
    body:
        'Daily study goals are optional and are not required to start learning. You can set, change, or remove your device-local goal in Settings at any time.',
    keywords: ['goal', 'daily goal', 'minutes per day', 'study time', 'habit'],
    actionLabel: 'Open Settings',
    actionRoute: '/settings',
  ),
  HelpTopic(
    id: 'motivation',
    category: HelpCategory.goalsAndMotivation,
    title: 'XP, streaks & celebrations',
    summary: 'Control optional motivation mechanics without affecting learning access.',
    body:
        'XP, streaks, and celebrations are optional motivation features. They do not control access to your learning content and can be adjusted in Motivation settings.',
    keywords: ['xp', 'streak', 'celebration', 'motivation', 'levels', 'gamification'],
    actionLabel: 'Open Motivation settings',
    actionRoute: '/settings/motivation',
  ),
  HelpTopic(
    id: 'create-learning-goal',
    category: HelpCategory.creatingContent,
    title: 'Create your own learning goal',
    summary: 'Create a custom target when the catalog does not contain what you need.',
    body:
        'In Library, tap Create to make a learning goal, study set, or lesson, or to import one. If a search finds nothing, Create starts from what you searched for. This is useful for a custom course, syllabus, certification plan, or personal topic.',
    keywords: ['create', 'my own', 'custom', 'goal', 'target', 'content'],
    actionLabel: 'Open Library',
    actionRoute: '/library',
  ),
  HelpTopic(
    id: 'account-settings',
    category: HelpCategory.accountAndSettings,
    title: 'Sign in and device settings',
    summary: 'Manage your account and device-local study preferences.',
    body:
        'Use the account control to sign in or open your profile. Settings includes device-local preferences such as notifications, daily goal, study batch size, theme, and recall behavior.',
    keywords: ['sign in', 'login', 'account', 'settings', 'notifications', 'theme'],
    actionLabel: 'Open Settings',
    actionRoute: '/settings',
  ),
  HelpTopic(
    id: 'choosing-what-to-learn',
    category: HelpCategory.goalsAndMotivation,
    title: 'Choosing what to learn',
    summary: 'Not sure what to learn? Answer a few taps and get a plan you can save.',
    body:
        'Open Help me figure it out from Learn, from Help me choose in Library, or from a goal or job page. Tap the answer closest to you; you can skip, say Not sure, or go back at any time. At the end you get a plan: what you are aiming for, why it fits, where you are starting and the first steps. Save it to keep it in Your plans, on this device only, and tick each step when you do it. Nothing you answer is sent anywhere.',
    keywords: [
      'choose', 'choosing', 'what to learn', 'not sure', 'help me choose', 'figure it out', 'plan', 'my plans',
      'your plans', 'career', 'job', 'interest', 'which course', 'right for me', 'lead to',
    ],
    actionLabel: 'Help me figure it out',
    actionRoute: '/figure-it-out',
    featureKey: SiteFeatureKeys.learningGoalFinder,
  ),
  HelpTopic(
    id: 'put-it-to-use',
    category: HelpCategory.goalsAndMotivation,
    title: 'Use what you learned',
    summary: 'Finished a course, certificate or degree? Find a job, school, licence, business help or your hobby.',
    body:
        'Open Put it to use from Learn or from the top of Library. It has your résumé, job-search tips, checklists, tests to get into school, schools and programs, paying for school, what to do after you pass a licence exam, how to start a business, and where to find clubs, leagues and events. Each official link says what to do if it does not open. You can also list what you have learned, here or anywhere else, and copy ready-made words to talk your plan through with any AI.',
    keywords: [
      'resume', 'résumé', 'cv', 'job', 'career', 'interview', 'school', 'college', 'fafsa', 'apprenticeship',
      'training', 'licence', 'license', 'certificate', 'certification', 'degree', 'finished', 'graduated',
      'business', 'hobby', 'sport', 'league', 'next step', 'what now', 'ai', 'chatgpt',
    ],
    actionLabel: 'Open Put it to use',
    actionRoute: '/put-it-to-use',
    featureKey: SiteFeatureKeys.learningPutItToUse,
  ),
  HelpTopic(
    id: 'dates-to-remember',
    category: HelpCategory.goalsAndMotivation,
    title: 'Dates to remember',
    summary: 'Get a reminder before a deadline, or add it to your own calendar.',
    body:
        "Next to some checked dates, like the FAFSA deadline, you can tap Add to calendar to save a calendar file on your device, or Remind me to get a notification from LearningApp (you need to be logged in and have reminders on). You pick which days before to hear about it, up to 3 months ahead. A licence or certificate in What I've learned has Remind me to renew, which can repeat every 1 to 4 years. Your dates are in Settings › Reminders; without reminders there, you can still add any date to your calendar. Always check the real date on the official site.",
    keywords: [
      'deadline', 'date', 'reminder', 'remind', 'calendar', 'ics', 'fafsa', 'renew', 'renewal', 'licence',
      'license', 'certificate', 'expire', 'notification',
    ],
    actionLabel: 'Open Reminders',
    actionRoute: '/settings/reminders',
    featureKey: SiteFeatureKeys.learningDateTools,
  ),
];
