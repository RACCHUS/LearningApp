import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/goal_finder/ai_chat_answer.dart';

const _good = '''
Sure! Here is what I found.

## 1. What it is
Beekeeping is keeping colonies of honey bees in hives. People do it for honey, wax and pollination.

## 2. Official certificate, licence or degree
There is no licence to keep bees, but many states ask you to register your hives.
- Florida Department of Agriculture (FDACS) runs registration: https://www.fdacs.gov/Agriculture-Industry/Bees-Apiculture.

## 3. Best free ways to learn it
- Beekeeping basics | Penn State Extension | https://extension.psu.edu/beekeeping-basics | Sign-up: no
- Bee College videos | University of Florida | https://entnemdept.ufl.edu/honey-bee/ | Sign-up: yes
- [Bee Informed](https://beeinformed.org/?utm_source=chat) – by Bee Informed Partnership
- A local beekeeping club | your area | Sign-up: no

## 4. Steps from where I am
1. Read a beginner guide (1–2 weeks)
2. Join a club and visit a hive (1 month)
3. Start with one hive in spring (a season)

## 5. Safety, rules or costs
Bee stings can cause allergic reactions. A hive and tools cost about \$300.

## 6. How to check I've learned it
You can inspect a hive on your own and spot the queen.
''';

void main() {
  group('AiChatPrompt', () {
    test(
      'asks for the six fixed headings, in order, with the learner\'s answers',
      () {
        final prompt = AiChatPrompt.build(
          topic: '  beekeeping\n',
          level: 'I know a little',
          state: 'Florida',
        );
        expect(prompt, startsWith('I want to learn: beekeeping.'));
        expect(prompt, contains('Where I am with it now: I know a little.'));
        expect(prompt, contains('I live in Florida, in the United States.'));
        var at = -1;
        for (final (i, part) in AiChatPart.values.indexed) {
          final next = prompt.indexOf('## ${i + 1}. ${part.heading}');
          expect(next, greaterThan(at), reason: part.heading);
          at = next;
        }
        expect(prompt, contains('Free only'));
      },
    );

    test('leaves out what the learner did not say', () {
      final prompt = AiChatPrompt.build(topic: '');
      expect(prompt, startsWith('I want to learn: something new.'));
      expect(prompt, isNot(contains('Where I am')));
      expect(prompt, isNot(contains('I live in')));
    });

    test('caps and cleans the topic', () {
      expect(AiChatPrompt.cleanTopic('a\u0000b   c'), 'a b c');
      expect(AiChatPrompt.cleanTopic('x' * 300).length, AiChatPrompt.maxTopic);
    });

    test('links to ChatGPT, Gemini and Claude', () {
      expect(
        [for (final c in AiChatPrompt.chats) c.name],
        ['ChatGPT', 'Gemini', 'Claude'],
      );
      for (final c in AiChatPrompt.chats) {
        expect(c.url, startsWith('https://'));
      }
    });
  });

  group('AiChatAnswer.read: a good answer', () {
    final answer = AiChatAnswer.read(_good);

    test(
      'finds all six parts and leaves out text before the first heading',
      () {
        expect(answer.isEmpty, isFalse);
        expect(answer.isPartial, isFalse);
        expect(answer.missing, isEmpty);
        expect(
          answer.lines(AiChatPart.whatItIs).single,
          startsWith('Beekeeping is keeping'),
        );
        expect(
          answer.parts.values.expand((l) => l),
          isNot(contains(contains('Here is what I found'))),
        );
      },
    );

    test('reads the free ways: name, who runs it, website and sign-up', () {
      expect(answer.freeWays, hasLength(4));
      final first = answer.freeWays[0];
      expect(first.name, 'Beekeeping basics');
      expect(first.by, 'Penn State Extension');
      expect(first.link?.url, 'https://extension.psu.edu/beekeeping-basics');
      expect(first.link?.site, 'extension.psu.edu');
      expect(first.signUp, isFalse);
      expect(answer.freeWays[1].signUp, isTrue);
      // A Markdown link: the name, and the address without tracking.
      final third = answer.freeWays[2];
      expect(third.name, 'Bee Informed');
      expect(third.link?.url, 'https://beeinformed.org/');
      expect(third.by, 'Bee Informed Partnership');
      // No address given: kept, with no link.
      expect(answer.freeWays[3].name, 'A local beekeeping club');
      expect(answer.freeWays[3].link, isNull);
    });

    test(
      'keeps the credential lines and the issuer link, shown by website',
      () {
        // "There is no licence" counts as none; the card still says to
        // confirm with the issuer because the answer names one.
        expect(answer.noCredential, isTrue);
        expect(answer.credentialLinks.single.site, 'fdacs.gov');
        expect(answer.credentialLinks.single.url, isNot(endsWith('.')));
      },
    );

    test('numbered steps under Steps stay steps, not headings', () {
      expect(answer.lines(AiChatPart.steps), hasLength(3));
      expect(answer.lines(AiChatPart.safety).single, startsWith('Bee stings'));
      expect(
        answer.lines(AiChatPart.check).single,
        startsWith('You can inspect'),
      );
    });
  });

  group('AiChatAnswer.read: other ways chats write headings', () {
    test('bold headings with the text on the same line', () {
      final answer = AiChatAnswer.read('''
**1. What it is:** Knitting makes fabric from yarn with two needles.
**2. Official certificate, licence or degree:** None, it's an informal skill.
**3. Best free ways to learn it:**
1. Knitting Help (by the Craft Yarn Council) – https://www.craftyarncouncil.com/
**4. Steps from where I am:**
1. Safety first: learn to hold the needles (a week)
**5. Safety, rules or costs:** Yarn and needles cost about \$15.
**6. How to check I've learned it:** Knit a scarf.
''');
      expect(answer.missing, isEmpty);
      expect(
        answer.lines(AiChatPart.whatItIs).single,
        startsWith('Knitting makes'),
      );
      expect(answer.noCredential, isTrue);
      expect(answer.freeWays.single.name, 'Knitting Help');
      expect(answer.freeWays.single.by, 'the Craft Yarn Council');
      expect(answer.freeWays.single.link?.site, 'craftyarncouncil.com');
      // "1. Safety first" is a step, not the Safety heading.
      expect(answer.lines(AiChatPart.steps).single, contains('Safety first'));
      expect(answer.lines(AiChatPart.safety).single, contains('\$15'));
    });

    test('plain headings ending in a colon, curly apostrophes, any case', () {
      final answer = AiChatAnswer.read(
        'WHAT IT IS:\nA thing.\nSafety, rules or costs:\nCareful.\n'
        'How to check you’ve learned it\nTry it.\n',
      );
      expect(answer.parts.keys, [
        AiChatPart.whatItIs,
        AiChatPart.safety,
        AiChatPart.check,
      ]);
    });
  });

  group('AiChatAnswer.read: partial answers', () {
    test('says which parts are missing', () {
      final answer = AiChatAnswer.read(
        '## What it is\nPottery is shaping clay.\n\n## Steps from where I am\n1. Take a class.\n',
      );
      expect(answer.isEmpty, isFalse);
      expect(answer.isPartial, isTrue);
      expect(answer.missing, [
        AiChatPart.credential,
        AiChatPart.freeWays,
        AiChatPart.safety,
        AiChatPart.check,
      ]);
      expect(answer.freeWays, isEmpty);
    });

    test('a heading given twice is read once; the second is body text', () {
      final answer = AiChatAnswer.read(
        '## What it is\nOne.\n## What it is\nTwo.\n',
      );
      expect(answer.lines(AiChatPart.whatItIs), [
        'One.',
        '## What it is',
        'Two.',
      ]);
    });

    test('caps lines per part and the length of each line', () {
      final many = List.generate(30, (i) => 'line $i').join('\n');
      final answer = AiChatAnswer.read(
        '## Safety, rules or costs\n$many\n${'x' * 1000}',
      );
      expect(answer.lines(AiChatPart.safety), hasLength(AiChatAnswer.maxLines));
      final long = AiChatAnswer.read('## What it is\n${'y' * 1000}');
      expect(
        long.lines(AiChatPart.whatItIs).single.length,
        AiChatAnswer.maxLineLength + 1,
      );
    });

    test('keeps at most five free ways', () {
      final ways = List.generate(
        8,
        (i) => '- Way $i | Someone | https://example$i.org',
      ).join('\n');
      final answer = AiChatAnswer.read('## Best free ways to learn it\n$ways');
      expect(answer.freeWays, hasLength(AiChatAnswer.maxFreeWays));
    });

    test('reads only the start of a very long paste', () {
      final answer = AiChatAnswer.read('## What it is\nA.\n${'z ' * 20000}');
      expect(answer.cut, isTrue);
      expect(answer.lines(AiChatPart.whatItIs).first, 'A.');
    });
  });

  group('AiChatAnswer.read: junk', () {
    test('empty or unrelated text finds nothing', () {
      expect(AiChatAnswer.read('').isEmpty, isTrue);
      expect(AiChatAnswer.read('   \n\n').isEmpty, isTrue);
      expect(
        AiChatAnswer.read('Hello! How can I help you today?').isEmpty,
        isTrue,
      );
      expect(AiChatAnswer.read('{"a": 1, "b": [2, 3]}').isEmpty, isTrue);
    });

    test('a sentence that only starts like a heading is not one', () {
      expect(
        AiChatAnswer.read(
          'Steps are important when you learn anything new, so take them slowly.',
        ).isEmpty,
        isTrue,
      );
      expect(
        AiChatAnswer.read(
          'What it is that you want to learn is up to you and nobody else really.',
        ).isEmpty,
        isTrue,
      );
    });

    test('unsafe or odd links are dropped; the text stays', () {
      final answer = AiChatAnswer.read('''
## Best free ways to learn it
- Plain web | Someone | http://insecure.example.org
- Script | Someone | javascript:alert(1)
- Sign in | Someone | https://user:pw@example.org/path
- Data | Someone | data:text/html,hi
''');
      expect(answer.freeWays, hasLength(4));
      for (final w in answer.freeWays) {
        expect(w.link, isNull, reason: w.name);
      }
      expect(answer.freeWays.map((w) => w.name), [
        'Plain web',
        'Script',
        'Sign in',
        'Data',
      ]);
    });

    test('control characters are removed', () {
      final answer = AiChatAnswer.read('## What it is\nA\u0007 bell\u0000.');
      expect(answer.lines(AiChatPart.whatItIs).single, 'A bell .');
    });
  });
}
