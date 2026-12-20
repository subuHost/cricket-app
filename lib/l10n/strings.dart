import 'package:flutter/foundation.dart';

/// Very small translation helper.
///
/// Screens call `tr('English text')`. When the app language is Hindi, the
/// Hindi text from [_hi] is returned; anything not translated yet falls back
/// to English. To add Marathi later, add a `_mr` map and a case below.
final appLanguage = ValueNotifier<String>('en');

String tr(String english) {
  if (appLanguage.value == 'hi') return _hi[english] ?? english;
  return english;
}

const languages = {'en': 'English', 'hi': 'हिन्दी'};

const _hi = <String, String>{
  // Navigation
  'Matches': 'मैच',
  'Tournaments': 'टूर्नामेंट',
  'Teams': 'टीमें',
  'Profile': 'प्रोफ़ाइल',
  // Sign-in and profile
  'Sign in with Google': 'Google से साइन इन करें',
  'Score local cricket, run tournaments and stream live.':
      'लोकल क्रिकेट स्कोर करें, टूर्नामेंट चलाएँ और लाइव स्ट्रीम करें।',
  'Your profile': 'आपकी प्रोफ़ाइल',
  'Name': 'नाम',
  'Phone number': 'फ़ोन नंबर',
  'City / village': 'शहर / गाँव',
  'Playing role': 'खेलने की भूमिका',
  'Batting style': 'बल्लेबाज़ी शैली',
  'Bowling style': 'गेंदबाज़ी शैली',
  'Language': 'भाषा',
  'Save': 'सेव करें',
  'Sign out': 'साइन आउट',
  'Edit profile': 'प्रोफ़ाइल बदलें',
  'Delete account': 'खाता हटाएँ',
  'Batter': 'बल्लेबाज़',
  'Bowler': 'गेंदबाज़',
  'All-rounder': 'ऑलराउंडर',
  'Wicket-keeper': 'विकेटकीपर',
  // Stats
  'Batting': 'बल्लेबाज़ी',
  'Bowling': 'गेंदबाज़ी',
  'Runs': 'रन',
  'Wickets': 'विकेट',
  'Average': 'औसत',
  'Strike rate': 'स्ट्राइक रेट',
  'Highest': 'सर्वाधिक',
  'Economy': 'इकॉनमी',
  'Best': 'सर्वश्रेष्ठ',
  'Innings': 'पारी',
  'Overs': 'ओवर',
  // Teams
  'My teams': 'मेरी टीमें',
  'New team': 'नई टीम',
  'Team name': 'टीम का नाम',
  'Short name (3 letters)': 'छोटा नाम (3 अक्षर)',
  'Players': 'खिलाड़ी',
  'Add player': 'खिलाड़ी जोड़ें',
  'Captain': 'कप्तान',
  'Vice-captain': 'उप-कप्तान',
  'Search by name or phone': 'नाम या फ़ोन से खोजें',
  'Add new player': 'नया खिलाड़ी जोड़ें',
  'No teams yet. Create your first team.':
      'अभी कोई टीम नहीं है। अपनी पहली टीम बनाएँ।',
  // Matches
  'Live now': 'अभी लाइव',
  'My matches': 'मेरे मैच',
  'New match': 'नया मैच',
  'Join with code': 'कोड से जुड़ें',
  'Match code': 'मैच कोड',
  'Join': 'जुड़ें',
  'Scorer': 'स्कोरर',
  'Camera': 'कैमरा',
  'Viewer': 'दर्शक',
  'Waiting for the organiser to approve you.':
      'आयोजक की मंज़ूरी का इंतज़ार है।',
  'Approve': 'मंज़ूर करें',
  'Reject': 'अस्वीकार करें',
  'Toss': 'टॉस',
  'Toss won by': 'टॉस जीता',
  'Chose to': 'चुना',
  'Bat': 'बल्लेबाज़ी',
  'Bowl': 'गेंदबाज़ी',
  'Playing XI': 'प्लेइंग XI',
  'Start match': 'मैच शुरू करें',
  'Ground': 'मैदान',
  'Overs per side': 'प्रति टीम ओवर',
  'Scorecard': 'स्कोरकार्ड',
  'Share on WhatsApp': 'WhatsApp पर शेयर करें',
  'Undo': 'वापस लें',
  'Swap strike': 'स्ट्राइक बदलें',
  'Take over scoring': 'स्कोरिंग अपने हाथ में लें',
  'Another phone is scoring this match.': 'इस मैच को दूसरा फ़ोन स्कोर कर रहा है।',
  'Select striker': 'स्ट्राइकर चुनें',
  'Select non-striker': 'नॉन-स्ट्राइकर चुनें',
  'Select bowler': 'गेंदबाज़ चुनें',
  'Select new batter': 'नया बल्लेबाज़ चुनें',
  'Start 2nd innings': 'दूसरी पारी शुरू करें',
  'Finish match': 'मैच समाप्त करें',
  'Wide': 'वाइड',
  'No ball': 'नो बॉल',
  'Bye': 'बाई',
  'Leg bye': 'लेग बाई',
  'Out': 'आउट',
  'How out?': 'कैसे आउट?',
  'Who is out?': 'कौन आउट?',
  'Fielder': 'फ़ील्डर',
  'This over': 'यह ओवर',
  'Need': 'चाहिए',
  'Target': 'लक्ष्य',
  'Go live': 'लाइव जाएँ',
  'Stop': 'रोकें',
  'Stream settings': 'स्ट्रीम सेटिंग',
  'Stream key': 'स्ट्रीम की',
  'Create YouTube live automatically': 'YouTube लाइव अपने आप बनाएँ',
  'Watch on YouTube': 'YouTube पर देखें',
  // Tournaments
  'New tournament': 'नया टूर्नामेंट',
  'Tournament name': 'टूर्नामेंट का नाम',
  'Points table': 'पॉइंट्स टेबल',
  'Fixtures': 'मैच सूची',
  'Leaderboard': 'लीडरबोर्ड',
  'Most runs': 'सबसे ज़्यादा रन',
  'Most wickets': 'सबसे ज़्यादा विकेट',
  'Add teams': 'टीमें जोड़ें',
  'Create round-robin fixtures': 'राउंड-रॉबिन मैच बनाएँ',
  'Sponsor': 'प्रायोजक',
  'Sponsor message': 'प्रायोजक संदेश',
  'Played': 'खेले',
  'Won': 'जीते',
  'Lost': 'हारे',
  'Points': 'अंक',
  'Cancel': 'रद्द करें',
  'Retry': 'फिर कोशिश करें',
  'Loading…': 'लोड हो रहा है…',
};
