import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'dart:math';

// بيانات وهمية للأصدقاء والفرق، في التطبيق الفعلي يجب جلبها من قاعدة البيانات
const DUMMY_FRIENDS = {
  'uid_friend_1': 'صديق ١',
  'uid_friend_2': 'صديق ٢',
  'uid_friend_3': 'صديق ٣',
  'uid_friend_4': 'صديق ٤',
};

const DUMMY_TEAMS = ['ريال مدريد', 'برشلونة', 'ليفربول', 'مانشستر سيتي', 'بايرن ميونخ', 'يوفنتوس'];

/// ---------------------------------------------------
/// الشاشة الرئيسية الأولى: إنشاء تحدي جديد
/// ---------------------------------------------------
class CreateChallengeScreen extends StatefulWidget {
  const CreateChallengeScreen({super.key});

  @override
  _CreateChallengeScreenState createState() => _CreateChallengeScreenState();
}

class _CreateChallengeScreenState extends State<CreateChallengeScreen> {
  String _challengeType = '1v1'; // النوع الافتراضي للتحدي
  List<String> _selectedPlayersUids = [];
  bool _isLoading = false;

  void _onPlayerSelected(String uid) {
    setState(() {
      if (_selectedPlayersUids.contains(uid)) {
        _selectedPlayersUids.remove(uid);
      } else {
        int maxPlayers = _challengeType == '1v1' ? 1 : 3;
        if (_selectedPlayersUids.length < maxPlayers) {
          _selectedPlayersUids.add(uid);
        }
      }
    });
  }

  Future<void> _sendChallenge() async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) return;

    int requiredPlayers = _challengeType == '1v1' ? 1 : 3;
    if (_selectedPlayersUids.length != requiredPlayers) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('الرجاء اختيار العدد الصحيح من اللاعبين')),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final allPlayers = [currentUser.uid, ..._selectedPlayersUids];
      
      // إعداد المشاركين مع حالتهم الأولية
      final participants = {
        for (var uid in allPlayers) uid: (uid == currentUser.uid ? 'accepted' : 'pending')
      };

      // إنشاء مستند التحدي في فايرستور
      final challengeDoc = await FirebaseFirestore.instance.collection('challenges').add({
        'creatorUid': currentUser.uid,
        'type': _challengeType,
        'participants': participants,
        'status': 'waiting_for_acceptances',
        'createdAt': FieldValue.serverTimestamp(),
      });
      
      // الانتقال إلى شاشة الانتظار بعد إنشاء التحدي بنجاح
      Navigator.of(context).pushReplacement(MaterialPageRoute(
        builder: (ctx) => ChallengeLobbyScreen(challengeId: challengeDoc.id),
      ));

    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('حدث خطأ: ${e.toString()}')),
      );
    } finally {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('تحدي جديد')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. اختيار نوع التحدي
            Text('اختر نوع التحدي', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: '1v1', label: Text('1 ضد 1'), icon: Icon(Icons.person)),
                ButtonSegment(value: '2v2', label: Text('2 ضد 2'), icon: Icon(Icons.group)),
              ],
              selected: {_challengeType},
              onSelectionChanged: (newSelection) {
                setState(() {
                  _challengeType = newSelection.first;
                  _selectedPlayersUids.clear(); // مسح اللاعبين عند تغيير النوع
                });
              },
            ),
            const SizedBox(height: 32),

            // 2. اختيار الأصدقاء
            Text('اختر الأصدقاء للتحدي', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8.0,
              runSpacing: 4.0,
              children: DUMMY_FRIENDS.entries.map((entry) {
                final isSelected = _selectedPlayersUids.contains(entry.key);
                return ChoiceChip(
                  label: Text(entry.value),
                  selected: isSelected,
                  onSelected: (_) => _onPlayerSelected(entry.key),
                  selectedColor: Theme.of(context).colorScheme.primary,
                  labelStyle: TextStyle(color: isSelected ? Colors.white : Colors.black),
                );
              }).toList(),
            ),
            const SizedBox(height: 40),

            // 3. زر إرسال التحدي
            if (_isLoading) const Center(child: CircularProgressIndicator()),
            if (!_isLoading)
              ElevatedButton.icon(
                icon: const Icon(Icons.send_rounded),
                label: const Text('إرسال التحدي'),
                onPressed: _sendChallenge,
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  textStyle: const TextStyle(fontSize: 18),
                ),
              ),
          ],
        ),
      ),
    );
  }
}


/// ---------------------------------------------------
/// الشاشة الثانية:ロビー (لوبي) انتظار قبول التحدي
/// ---------------------------------------------------
class ChallengeLobbyScreen extends StatelessWidget {
  final String challengeId;

  const ChallengeLobbyScreen({super.key, required this.challengeId});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('بانتظار قبول التحدي')),
      body: StreamBuilder<DocumentSnapshot>(
        stream: FirebaseFirestore.instance.collection('challenges').doc(challengeId).snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final challengeData = snapshot.data!.data() as Map<String, dynamic>;
          final participants = Map<String, String>.from(challengeData['participants']);
          final allAccepted = !participants.values.contains('pending');
          final currentUserUid = FirebaseAuth.instance.currentUser?.uid;

          // إذا قبل الجميع، انتقل إلى شاشة المباراة
          if (allAccepted) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              Navigator.of(context).pushReplacement(MaterialPageRoute(
                builder: (ctx) => ChallengeMatchScreen(challengeId: challengeId),
              ));
            });
          }

          return Padding(
            padding: const EdgeInsets.all(20.0),
            child: Column(
              children: [
                Text('اللاعبون المشاركون', style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 20),
                ...participants.entries.map((entry) {
                  return ListTile(
                    title: Text(DUMMY_FRIENDS[entry.key] ?? entry.key), // استبدل بأسماء حقيقية
                    trailing: Chip(
                      label: Text(entry.value == 'pending' ? 'بانتظار الموافقة' : 'وافق'),
                      backgroundColor: entry.value == 'pending' ? Colors.orange : Colors.green,
                    ),
                  );
                }).toList(),
                const Spacer(),
                if (participants[currentUserUid] == 'pending')
                  ElevatedButton(
                    onPressed: () async {
                      // منطق قبول التحدي
                      await FirebaseFirestore.instance.collection('challenges').doc(challengeId).update({
                        'participants.$currentUserUid': 'accepted',
                      });
                    },
                    child: const Text('قبول التحدي'),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// ---------------------------------------------------
/// الشاشة الثالثة: شاشة المباراة وإدخال النتيجة
/// ---------------------------------------------------
class ChallengeMatchScreen extends StatefulWidget {
  final String challengeId;

  const ChallengeMatchScreen({super.key, required this.challengeId});

  @override
  _ChallengeMatchScreenState createState() => _ChallengeMatchScreenState();
}

class _ChallengeMatchScreenState extends State<ChallengeMatchScreen> {
  final _score1Controller = TextEditingController();
  final _score2Controller = TextEditingController();
  bool _teamsAssigned = false;

  // دالة لتعيين الفرق عشوائياً وحفظها في قاعدة البيانات
  Future<void> _assignRandomTeams(DocumentReference challengeRef, Map<String, dynamic> challengeData) async {
    if (challengeData['type'] == '1v1' && challengeData['team1_random'] == null) {
      final players = (challengeData['participants'] as Map).keys.toList();
      final team1 = DUMMY_TEAMS[Random().nextInt(DUMMY_TEAMS.length)];
      String team2;
      do {
        team2 = DUMMY_TEAMS[Random().nextInt(DUMMY_TEAMS.length)];
      } while (team1 == team2);

      await challengeRef.update({
        'team1_random': team1,
        'team2_random': team2,
        'player1_uid': players[0], // قم بتحديد اللاعبين للفرق
        'player2_uid': players[1],
      });
      setState(() => _teamsAssigned = true);
    } else {
        setState(() => _teamsAssigned = true);
    }
  }

  // دالة لإنهاء المباراة وإنشاء طلب النتيجة
  Future<void> _submitScore(Map<String, dynamic> challengeData) async {
      final score1 = int.tryParse(_score1Controller.text);
      final score2 = int.tryParse(_score2Controller.text);

      if (score1 == null || score2 == null) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('الرجاء إدخال نتيجة صحيحة')));
          return;
      }

      // إنشاء مستند جديد في collection 'matches'
      await FirebaseFirestore.instance.collection('matches').add({
        'creator_uid': challengeData['creatorUid'],
        'players': (challengeData['participants'] as Map).keys.toList(),
        'team1_players_uid': [challengeData['player1_uid']],
        'team2_players_uid': [challengeData['player2_uid']],
        'team1_players_name': [DUMMY_FRIENDS[challengeData['player1_uid']]],
        'team2_players_name': [DUMMY_FRIENDS[challengeData['player2_uid']]],
        'team1_custom_name': challengeData['team1_random'],
        'team2_custom_name': challengeData['team2_random'],
        'team1_score': score1,
        'team2_score': score2,
        'status': 'pending', // يبدأ الطلب كـ pending
        'timestamp': FieldValue.serverTimestamp(),
        // ... أي بيانات أخرى تحتاجها
      });
      
      // تحديث حالة التحدي إلى 'completed'
      await FirebaseFirestore.instance.collection('challenges').doc(widget.challengeId).update({
        'status': 'completed',
        'score1': score1,
        'score2': score2,
      });

      Navigator.of(context).pop(); // العودة للشاشة السابقة
  }

  @override
  Widget build(BuildContext context) {
    final challengeRef = FirebaseFirestore.instance.collection('challenges').doc(widget.challengeId);
    final currentUserUid = FirebaseAuth.instance.currentUser?.uid;

    return Scaffold(
      appBar: AppBar(title: const Text('التحدي قائم!')),
      body: FutureBuilder<DocumentSnapshot>(
        future: challengeRef.get(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          
          final challengeData = snapshot.data!.data() as Map<String, dynamic>;
          final isCreator = challengeData['creatorUid'] == currentUserUid;
          
          if (!_teamsAssigned) {
              _assignRandomTeams(challengeRef, challengeData);
              return const Center(child: CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(Colors.amber)));
          }

          return Padding(
            padding: const EdgeInsets.all(20.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // عرض الفرق
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    Text(challengeData['team1_random'] ?? 'فريق ١', style: Theme.of(context).textTheme.headlineMedium),
                    Text('VS', style: Theme.of(context).textTheme.headlineSmall),
                    Text(challengeData['team2_random'] ?? 'فريق ٢', style: Theme.of(context).textTheme.headlineMedium),
                  ],
                ),
                const SizedBox(height: 40),

                // حقول إدخال النتيجة (تظهر للمنشئ فقط)
                if (isCreator) ...[
                  Row(
                    children: [
                      Expanded(child: TextField(controller: _score1Controller, keyboardType: TextInputType.number, textAlign: TextAlign.center, decoration: InputDecoration(labelText: 'نتيجة الفريق الأول'))),
                      const SizedBox(width: 20),
                      Expanded(child: TextField(controller: _score2Controller, keyboardType: TextInputType.number, textAlign: TextAlign.center, decoration: InputDecoration(labelText: 'نتيجة الفريق الثاني'))),
                    ],
                  ),
                  const SizedBox(height: 30),
                  ElevatedButton(
                    onPressed: () => _submitScore(challengeData),
                    child: const Text('إرسال النتيجة'),
                  )
                ] else
                  const Center(child: Text('بانتظار منشئ التحدي لإدخال النتيجة...')),
              ],
            ),
          );
        },
      ),
    );
  }
}
