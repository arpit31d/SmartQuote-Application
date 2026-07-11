// test_ai_modules.dart
// Standalone accuracy & precision test for Personalization and Data Sanitization modules
// Run: dart run test_ai_modules.dart
// Output: ai_modules_report.md

import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;

const String geminiApiKey = "AIzaSyCKuVxD6HbO1WGSITcpKikmeiNyR5QxeTo";
const String geminiUrl =
    "https://generativelanguage.googleapis.com/v1beta/models/gemini-flash-latest:generateContent";

Future<String> callGemini(String prompt) async {
  try {
    final response = await http.post(
      Uri.parse('$geminiUrl?key=$geminiApiKey'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        "contents": [
          {
            "parts": [
              {"text": prompt}
            ]
          }
        ]
      }),
    );
    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      if (data['candidates'] != null && data['candidates'].isNotEmpty) {
        return data['candidates'][0]['content']['parts'][0]['text'];
      }
      return "[NO TEXT GENERATED]";
    } else {
      return "[ERROR ${response.statusCode}: ${response.body.substring(0, response.body.length.clamp(0, 100))}]";
    }
  } catch (e) {
    return "[NETWORK ERROR: $e]";
  }
}

// Keyword-based tone evaluation (deterministic, reliable)
Map<String, dynamic> evaluateToneByKeywords(String output, String expectedTone) {
  final lower = output.toLowerCase();
  
  final toneKeywords = {
    'formal': {
      'positive': ['dear', 'sir', 'madam', 'sincerely', 'pleasure', 'privilege', 'esteemed', 'kindly', 'regards', 'pursuant', 'enclosed', 'request', 'convenience', 'formal', 'trust', 'respectfully'],
      'negative': ['hey', 'yo', 'buddy', 'cool', 'awesome', 'dude', 'gonna', 'wanna', 'lol'],
    },
    'casual': {
      'positive': ['hey', 'hi', 'hope', 'cool', 'awesome', 'check out', 'thanks', 'quick', '!', 'excited', 'love', 'great', 'fun', 'drop', 'hit'],
      'negative': ['dear sir', 'pursuant', 'enclosed', 'esteemed', 'hereby', 'aforementioned'],
    },
    'persuasive': {
      'positive': ['don\'t miss', 'act now', 'limited', 'exclusive', 'opportunity', 'imagine', 'transform', 'competitive', 'advantage', 'before', 'last chance', 'running out', 'save', 'special', 'upgrade', 'increase'],
      'negative': ['dear sir', 'pursuant', 'enclosed'],
    },
    'technical': {
      'positive': ['specification', 'throughput', 'latency', 'api', 'integration', 'benchmark', 'performance', 'architecture', 'compliance', 'security', 'encryption', 'uptime', 'deployment', 'concurrent', 'scalab', 'configur'],
      'negative': ['hey', 'buddy', 'cool', 'awesome'],
    },
    'empathetic': {
      'positive': ['understand', 'hear you', 'concern', 'challenge', 'support', 'help', 'together', 'flexible', 'comfort', 'smooth', 'ease', 'care', 'appreciate', 'feedback', 'important', 'matters'],
      'negative': ['act now', 'limited time', 'don\'t miss'],
    },
  };

  final keywords = toneKeywords[expectedTone];
  if (keywords == null) return {'matches': false, 'score': 0, 'detail': 'Unknown tone'};

  int positiveHits = 0;
  List<String> foundKeywords = [];
  for (final kw in keywords['positive']!) {
    if (lower.contains(kw)) {
      positiveHits++;
      foundKeywords.add(kw);
    }
  }

  int negativeHits = 0;
  for (final kw in keywords['negative']!) {
    if (lower.contains(kw)) negativeHits++;
  }

  final score = ((positiveHits / keywords['positive']!.length) * 100).clamp(0, 100);
  final penalty = negativeHits > 0 ? 15 * negativeHits : 0;
  final finalScore = (score - penalty).clamp(0, 100);
  final matches = finalScore >= 25 && positiveHits >= 2; // At least 2 keywords and 25% match

  return {
    'matches': matches,
    'score': finalScore.toInt(),
    'positive_hits': positiveHits,
    'total_keywords': keywords['positive']!.length,
    'found_keywords': foundKeywords.take(5).join(', '),
  };
}

// Keyword-based sanitization evaluation (deterministic, reliable)
Map<String, dynamic> evaluateSanitizationByKeywords(String output, List<String> expectedDataPoints) {
  final lower = output.toLowerCase();
  List<String> found = [];
  List<String> missing = [];

  for (final dp in expectedDataPoints) {
    if (lower.contains(dp.toLowerCase())) {
      found.add(dp);
    } else {
      missing.add(dp);
    }
  }

  final score = expectedDataPoints.isEmpty ? 100 : ((found.length / expectedDataPoints.length) * 100).toInt();
  return {
    'found': found,
    'missing': missing,
    'score': score,
  };
}

void main() async {
  final report = StringBuffer();
  report.writeln('# AI Modules Accuracy & Precision Report');
  report.writeln('');
  report.writeln('Generated: ${DateTime.now().toIso8601String()}');
  report.writeln('');
  report.writeln('> Evaluation uses deterministic keyword matching for reliability.');
  report.writeln('');

  // =========================================================================
  // SECTION 1: TONE PERSONALIZATION TESTS
  // =========================================================================
  report.writeln('## 1. Tone Personalization Module');
  report.writeln('');
  report.writeln('Tests whether the AI matches the tone of past messages when generating new content.');
  report.writeln('Each test provides 5 past messages in a specific tone, then asks AI to generate a new message matching that style.');
  report.writeln('');

  final toneTests = [
    {
      'name': 'Formal Business Tone',
      'pastMessages': [
        'Dear Sir/Madam, It is our privilege to present you with our comprehensive product portfolio. We trust our offerings will meet your esteemed requirements.',
        'We would like to formally extend our gratitude for considering our services. Please find enclosed the detailed quotation as per our discussion.',
        'Pursuant to our recent correspondence, we are pleased to submit the revised pricing structure for your kind consideration.',
        'It would be our pleasure to arrange a meeting at your earliest convenience to discuss the terms further.',
        'We remain at your disposal for any further clarification you may require regarding the enclosed proposal.',
      ],
      'expectedTone': 'formal',
      'newPrompt': 'Write a follow-up message for a client who requested a product demo.',
    },
    {
      'name': 'Casual Friendly Tone',
      'pastMessages': [
        'Hey! Just wanted to check in and see how things are going with the products. Let me know if you need anything!',
        'Hi there! Hope you had a great weekend. Quick update - we have some cool new deals coming up!',
        'What\'s up! Thought I\'d drop you a note about our latest offers. They\'re pretty awesome, you should check them out.',
        'Hey buddy! Thanks for the order - you\'re gonna love this stuff. Hit me up if you want to see more options!',
        'Yo! Just a heads up that we\'re running a flash sale next week. Figured you\'d want first dibs!',
      ],
      'expectedTone': 'casual',
      'newPrompt': 'Write a follow-up message for a client who requested a product demo.',
    },
    {
      'name': 'Persuasive Sales Tone',
      'pastMessages': [
        'Don\'t miss out on this incredible opportunity! Our exclusive offer saves you 30% compared to competitors.',
        'Act now before this limited-time deal expires! Our top-selling product is flying off the shelves.',
        'Imagine the competitive advantage you\'ll gain with our solution. Your competitors are already upgrading - are you?',
        'This is your chance to transform your business. Our clients see an average 40% increase in efficiency.',
        'Time is running out! Only 5 spots left at this special price. Secure yours before it\'s too late.',
      ],
      'expectedTone': 'persuasive',
      'newPrompt': 'Write a follow-up message for a client who requested a product demo.',
    },
    {
      'name': 'Technical Expert Tone',
      'pastMessages': [
        'Based on our analysis, the SKU-4200 series offers a throughput of 2.4 GHz with 99.97% uptime SLA.',
        'The integration leverages RESTful APIs with OAuth 2.0 authentication, ensuring enterprise-grade security.',
        'Our benchmarks indicate a 15ms latency reduction and 23% improvement in transaction processing speed.',
        'The technical specifications include dual-redundancy failover, AES-256 encryption, and ISO 27001 compliance.',
        'Per the system architecture review, I recommend the distributed deployment model for your 500+ concurrent users.',
      ],
      'expectedTone': 'technical',
      'newPrompt': 'Write a follow-up message for a client who requested a product demo.',
    },
    {
      'name': 'Empathetic Consultative Tone',
      'pastMessages': [
        'I completely understand your concerns about budget constraints. Let me find a solution that works for you.',
        'I hear you - switching vendors is a big decision. I\'m here to make this transition as smooth as possible.',
        'Your feedback really matters to us. I want to make sure we address every concern before moving forward.',
        'I know cash flow can be tight this quarter. Let\'s explore flexible payment options that ease the burden.',
        'I appreciate you sharing your challenges. Let me work with our team to craft a customized package for you.',
      ],
      'expectedTone': 'empathetic',
      'newPrompt': 'Write a follow-up message for a client who requested a product demo.',
    },
  ];

  int tonePass = 0;
  int toneTotal = toneTests.length;
  List<int> toneScores = [];

  report.writeln('| # | Test Case | Expected Tone | Keywords Found | Score | Result |');
  report.writeln('|---|-----------|---------------|----------------|-------|--------|');

  for (int i = 0; i < toneTests.length; i++) {
    final test = toneTests[i];
    stdout.write('  Running tone test ${i + 1}/${toneTests.length}: ${test['name']}...');

    final pastMsgs = (test['pastMessages'] as List<String>).join('\n---\n');
    final fullPrompt =
        '${test['newPrompt']}\n\n'
        '[TONE MATCHING INSTRUCTION]\n'
        'Analyze the following past messages from this salesperson. '
        'You MUST match their writing style, tone, formality level, vocabulary patterns, '
        'greeting style, and sentence structure. Mirror their personality in your response.\n'
        '[Past Messages - Analyze these for tone & style]\n$pastMsgs';

    final output = await callGemini(fullPrompt);
    await Future.delayed(const Duration(seconds: 4));

    final eval = evaluateToneByKeywords(output, test['expectedTone'] as String);
    final matches = eval['matches'] as bool;
    final score = eval['score'] as int;
    final foundKw = eval['found_keywords'] ?? '';
    if (matches) tonePass++;
    toneScores.add(score);

    report.writeln('| ${i + 1} | ${test['name']} | ${test['expectedTone']} | $foundKw | $score% | ${matches ? '✅ PASS' : '❌ FAIL'} |');
    stdout.writeln(' ${matches ? 'PASS' : 'FAIL'} (score: $score%, keywords: $foundKw)');
  }

  final avgToneScore = toneScores.isEmpty ? 0.0 : toneScores.reduce((a, b) => a + b) / toneScores.length;
  report.writeln('');
  report.writeln('**Tone Personalization Accuracy: $tonePass/$toneTotal (${(tonePass / toneTotal * 100).toStringAsFixed(1)}%)**');
  report.writeln('');
  report.writeln('**Average Tone Score: ${avgToneScore.toStringAsFixed(1)}%**');
  report.writeln('');

  // =========================================================================
  // SECTION 2: DATA SANITIZATION TESTS
  // =========================================================================
  report.writeln('## 2. Data Sanitization Module');
  report.writeln('');
  report.writeln('Tests whether the AI incorporates selected client data points into generated messages.');
  report.writeln('Each test provides specific client data and checks if those data points appear in the AI output.');
  report.writeln('');

  final sanitizationTests = [
    {
      'name': 'Full Business Profile',
      'clientName': 'Acme Industries',
      'clientType': 'distributor',
      'sanitizationContext':
          '[Client Business Context - Use this to personalize the message]\n'
          'Client Scale: Large Enterprise\n'
          'Priority Classification: High Priority\n'
          'Business Industry: Manufacturing\n'
          'Years in Business: 25',
      'expectedDataPoints': ['enterprise', 'manufacturing', '25', 'priority'],
    },
    {
      'name': 'SME with GST',
      'clientName': 'QuickTech Solutions',
      'clientType': 'sme',
      'sanitizationContext':
          '[Client Business Context - Use this to personalize the message]\n'
          'GST Number: 29ABCDE1234F1ZK\n'
          'Business Industry: IT Services\n'
          'Client Scale: Small',
      'expectedDataPoints': ['gst', 'it services', 'small'],
    },
    {
      'name': 'New Startup Client',
      'clientName': 'FreshStart Co',
      'clientType': 'retailer',
      'sanitizationContext':
          '[Client Business Context - Use this to personalize the message]\n'
          'Client Scale: Startup\n'
          'Years in Business: 1\n'
          'Business Industry: E-commerce',
      'expectedDataPoints': ['startup', 'e-commerce'],
    },
    {
      'name': 'Minimal Data (Only Priority)',
      'clientName': 'Priority Corp',
      'clientType': 'sme',
      'sanitizationContext':
          '[Client Business Context - Use this to personalize the message]\n'
          'Priority Classification: VIP',
      'expectedDataPoints': ['vip'],
    },
    {
      'name': 'No Sanitization Data',
      'clientName': 'Generic Client',
      'clientType': 'retailer',
      'sanitizationContext': '',
      'expectedDataPoints': <String>[],
    },
  ];

  int sanitizationPass = 0;
  int sanitizationTotal = sanitizationTests.where((t) => (t['expectedDataPoints'] as List).isNotEmpty).length;
  List<int> sanitizationScores = [];

  report.writeln('| # | Test Case | Data Points Sent | Found in Output | Score | Result |');
  report.writeln('|---|-----------|-----------------|-----------------|-------|--------|');

  for (int i = 0; i < sanitizationTests.length; i++) {
    final test = sanitizationTests[i];
    stdout.write('  Running sanitization test ${i + 1}/${sanitizationTests.length}: ${test['name']}...');

    final expectedPoints = List<String>.from(test['expectedDataPoints'] as List);

    if (expectedPoints.isEmpty) {
      report.writeln('| ${i + 1} | ${test['name']} | None | N/A | N/A | ⬜ SKIP |');
      stdout.writeln(' SKIP (no data points)');
      continue;
    }

    final prompt =
        'Write a professional 2-sentence sales greeting for a client named "${test['clientName']}" '
        'who is a "${test['clientType']}" located in "India". '
        'You MUST incorporate the following client business data into your message naturally.\n\n'
        '${test['sanitizationContext']}';

    final output = await callGemini(prompt);
    await Future.delayed(const Duration(seconds: 4));

    final eval = evaluateSanitizationByKeywords(output, expectedPoints);
    final score = eval['score'] as int;
    final found = eval['found'] as List<String>;
    final missing = eval['missing'] as List<String>;
    final passes = score >= 50;
    if (passes) sanitizationPass++;
    sanitizationScores.add(score);

    report.writeln('| ${i + 1} | ${test['name']} | ${expectedPoints.join(", ")} | ${found.join(", ")} | $score% | ${passes ? '✅ PASS' : '❌ FAIL'} |');
    stdout.writeln(' ${passes ? 'PASS' : 'FAIL'} (score: $score%, found: ${found.join(", ")}, missing: ${missing.join(", ")})');
  }

  final avgSanitizationScore = sanitizationScores.isEmpty
      ? 0.0
      : sanitizationScores.reduce((a, b) => a + b) / sanitizationScores.length;
  report.writeln('');
  report.writeln('**Data Sanitization Accuracy: $sanitizationPass/$sanitizationTotal (${(sanitizationPass / sanitizationTotal * 100).toStringAsFixed(1)}%)**');
  report.writeln('');
  report.writeln('**Average Incorporation Score: ${avgSanitizationScore.toStringAsFixed(1)}%**');
  report.writeln('');

  // =========================================================================
  // SUMMARY
  // =========================================================================
  report.writeln('## Summary');
  report.writeln('');
  report.writeln('| Module | Tests Passed | Accuracy | Avg Score |');
  report.writeln('|--------|-------------|----------|-----------|');
  report.writeln('| Tone Personalization | $tonePass/$toneTotal | ${(tonePass / toneTotal * 100).toStringAsFixed(1)}% | ${avgToneScore.toStringAsFixed(1)}% |');
  report.writeln('| Data Sanitization | $sanitizationPass/$sanitizationTotal | ${sanitizationTotal > 0 ? (sanitizationPass / sanitizationTotal * 100).toStringAsFixed(1) : 'N/A'}% | ${avgSanitizationScore.toStringAsFixed(1)}% |');
  report.writeln('');
  report.writeln('### Methodology');
  report.writeln('- **Tone evaluation**: Keyword matching against tone-specific vocabulary (formal words vs casual words, etc.)');
  report.writeln('- **Sanitization evaluation**: Direct keyword search for expected data points in AI output');
  report.writeln('- A tone test passes if ≥2 tone keywords are found and score ≥25%');
  report.writeln('- A sanitization test passes if ≥50% of expected data points are found in output');
  report.writeln('- Campaign email sending is verified separately via manual test');

  // Write report
  final reportFile = File('ai_modules_report.md');
  await reportFile.writeAsString(report.toString());
  stdout.writeln('\n✅ Report saved to: ${reportFile.absolute.path}');
}
