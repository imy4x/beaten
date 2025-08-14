import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'match_details_screen.dart'; // To reuse the details screen

class FriendProfileScreen extends StatefulWidget {
  final String friendUid;
  final String friendDisplayName;

  const FriendProfileScreen({
    super.key,
    required this.friendUid,
    required this.friendDisplayName,
  });

  @override
  State<FriendProfileScreen> createState() => _FriendProfileScreenState();
}

class _FriendProfileScreenState extends State<FriendProfileScreen> {
  late final String _currentUserUid;

  @override
  void initState() {
    super.initState();
    _currentUserUid = FirebaseAuth.instance.currentUser!.uid;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.friendDisplayName),
      ),
      body: StreamBuilder<QuerySnapshot>(
        // --- [تصحيح] جلب كل مباريات المستخدم الحالي أولاً ---
        stream: FirebaseFirestore.instance
            .collection('matches')
            .where('players', arrayContains: _currentUserUid)
            .orderBy('timestamp', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('حدث خطأ: ${snapshot.error}'));
          }
          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return const Center(
              child: Text(
                'لا توجد مواجهات بينكما بعد.',
                style: TextStyle(fontSize: 18),
              ),
            );
          }

          // --- [تصحيح] تصفية النتائج لإظهار المواجهات مع الصديق المحدد فقط ---
          final allMyMatches = snapshot.data!.docs;
          final matchesAgainstFriend = allMyMatches.where((doc) {
            final data = doc.data() as Map<String, dynamic>;
            final players = List<String>.from(data['players'] ?? []);
            return players.contains(widget.friendUid);
          }).toList();
          
          if (matchesAgainstFriend.isEmpty) {
            return const Center(
              child: Text(
                'لا توجد مواجهات بينكما بعد.',
                style: TextStyle(fontSize: 18),
              ),
            );
          }

          final stats = _calculateStats(matchesAgainstFriend);

          return ListView(
            padding: const EdgeInsets.all(8.0),
            children: [
              _buildStatsCard(stats),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8.0),
                child: Text(
                  'آخر المواجهات',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(height: 8),
              ...matchesAgainstFriend.map((doc) => _buildMatchCard(doc)).toList(),
            ],
          );
        },
      ),
    );
  }

  // --- Helper method to calculate statistics ---
  Map<String, int> _calculateStats(List<QueryDocumentSnapshot> matches) {
    int totalMatches = 0;
    int myWins = 0;
    int friendWins = 0;
    int draws = 0;

    for (var doc in matches) {
      final match = doc.data() as Map<String, dynamic>;
      if (match['status'] != 'confirmed') continue;

      totalMatches++;
      
      final List team1Players = match['team1_players_uid'];
      final int team1Score = match['team1_score'];
      final int team2Score = match['team2_score'];

      if (team1Score == team2Score) {
        draws++;
      } else if (team1Players.contains(_currentUserUid)) { // I am in team 1
        if (team1Score > team2Score) myWins++; else friendWins++;
      } else { // I am in team 2
        if (team2Score > team1Score) myWins++; else friendWins++;
      }
    }

    return {
      'total': totalMatches,
      'myWins': myWins,
      'friendWins': friendWins,
      'draws': draws,
    };
  }

  // --- UI Widget for the statistics card ---
  Widget _buildStatsCard(Map<String, int> stats) {
    return Card(
      elevation: 6,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            Text('ملخص المواجهات', style: Theme.of(context).textTheme.titleLarge),
            const Divider(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _StatItem(label: 'فزت', value: stats['myWins']!, color: Colors.green),
                _StatItem(label: 'خسر', value: stats['friendWins']!, color: Colors.red),
                _StatItem(label: 'تعادل', value: stats['draws']!, color: Colors.amber),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'إجمالي المواجهات المؤكدة: ${stats['total']}',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Colors.white70),
            ),
          ],
        ),
      ),
    );
  }

  // --- UI Widget for a single match card ---
  Widget _buildMatchCard(DocumentSnapshot doc) {
    final match = doc.data() as Map<String, dynamic>;
    final List<String> team1Names = List<String>.from(match['team1_players_name'] ?? []);
    final List<String> team2Names = List<String>.from(match['team2_players_name'] ?? []);
    final int team1Score = match['team1_score'];
    final int team2Score = match['team2_score'];
    final status = match['status'];

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: InkWell(
        onTap: () => Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => MatchDetailsScreen(matchId: doc.id),
        )),
        borderRadius: BorderRadius.circular(15.0),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  Expanded(child: Text(team1Names.join(' و '), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold))),
                  Text("$team1Score - $team2Score", style: Theme.of(context).textTheme.headlineSmall),
                  Expanded(child: Text(team2Names.join(' و '), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold))),
                ],
              ),
              const SizedBox(height: 8),
              Chip(
                label: Text(status),
                backgroundColor: status == 'confirmed' ? Colors.green.withOpacity(0.3) : Colors.orange.withOpacity(0.3),
              )
            ],
          ),
        ),
      ),
    );
  }
}

// A small helper widget for displaying a single stat item
class _StatItem extends StatelessWidget {
  final String label;
  final int value;
  final Color color;
  const _StatItem({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value.toString(),
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(color: color, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        Text(label, style: Theme.of(context).textTheme.bodyLarge),
      ],
    );
  }
}
