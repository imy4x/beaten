import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'add_match_screen.dart';
import 'match_details_screen.dart';

class ResultsScreen extends StatefulWidget {
  const ResultsScreen({super.key});

  @override
  State<ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends State<ResultsScreen> {
  final Map<String, String> _userNamesCache = {};

  Future<String> _getUserName(String uid) async {
    if (_userNamesCache.containsKey(uid)) {
      return _userNamesCache[uid]!;
    }
    try {
      final userDoc = await FirebaseFirestore.instance.collection('users').doc(uid).get();
      final displayName = userDoc.data()?['displayName'] ?? 'مجهول';
      if (mounted) {
        setState(() {
          _userNamesCache[uid] = displayName;
        });
      }
      return displayName;
    } catch (e) {
      return 'مجهول';
    }
  }

  // [تعديل] دالة حساب الإحصائيات لإضافة تفاصيل أكثر
  Map<String, dynamic> _calculatePersonalStats(List<QueryDocumentSnapshot> matches, String currentUserUid) {
    int soloWins = 0;
    int soloLosses = 0;
    int teamWins = 0;
    int teamLosses = 0;
    
    final Map<String, int> teammatePlayCount = {};
    final Map<String, int> teammateWinCount = {};
    final Map<String, int> customTeamPlayCount = {};
    final Map<String, int> customTeamWinCount = {};

    for (var doc in matches) {
      final match = doc.data() as Map<String, dynamic>;
      if (match['status'] != 'confirmed') continue;

      final List<String> team1Uids = List<String>.from(match['team1_players_uid'] ?? []);
      final List<String> team2Uids = List<String>.from(match['team2_players_uid'] ?? []);
      final int team1Score = (match['team1_score'] as num?)?.toInt() ?? 0;
      final int team2Score = (match['team2_score'] as num?)?.toInt() ?? 0;
      final String? team1CustomName = match['team1_custom_name'];
      final String? team2CustomName = match['team2_custom_name'];

      final bool amIInTeam1 = team1Uids.contains(currentUserUid);
      final myTeamUids = amIInTeam1 ? team1Uids : team2Uids;
      final String? myTeamCustomName = amIInTeam1 ? team1CustomName : team2CustomName;
      final bool isSolo = myTeamUids.length == 1;
      
      final bool isWinner = amIInTeam1 ? (team1Score > team2Score) : (team2Score > team1Score);
      final bool isDraw = team1Score == team2Score;

      if (isDraw) continue;

      if (isSolo) {
        if (isWinner) soloWins++; else soloLosses++;
      } else {
        if (isWinner) teamWins++; else teamLosses++;
        
        // إحصائيات الزملاء
        final teammates = myTeamUids.where((uid) => uid != currentUserUid);
        for (final mateUid in teammates) {
          teammatePlayCount[mateUid] = (teammatePlayCount[mateUid] ?? 0) + 1;
          if (isWinner) {
            teammateWinCount[mateUid] = (teammateWinCount[mateUid] ?? 0) + 1;
          }
        }

        // [جديد] إحصائيات أسماء الفرق
        if (myTeamCustomName != null && myTeamCustomName.isNotEmpty) {
          customTeamPlayCount[myTeamCustomName] = (customTeamPlayCount[myTeamCustomName] ?? 0) + 1;
          if (isWinner) {
            customTeamWinCount[myTeamCustomName] = (customTeamWinCount[myTeamCustomName] ?? 0) + 1;
          }
        }
      }
    }

    // العثور على أفضل زميل وأفضل فريق
    String? favoriteTeammateUid;
    int favoriteTeammatePlayCount = 0;
    if (teammatePlayCount.isNotEmpty) {
      final entry = teammatePlayCount.entries.reduce((a, b) => a.value > b.value ? a : b);
      favoriteTeammateUid = entry.key;
      favoriteTeammatePlayCount = entry.value;
    }
    
    String? mostSuccessfulTeammateUid;
    int mostSuccessfulTeammateWinCount = 0;
    if (teammateWinCount.isNotEmpty) {
      final entry = teammateWinCount.entries.reduce((a, b) => a.value > b.value ? a : b);
      mostSuccessfulTeammateUid = entry.key;
      mostSuccessfulTeammateWinCount = entry.value;
    }

    String? favoriteCustomTeamName;
    int favoriteCustomTeamPlayCount = 0;
    if (customTeamPlayCount.isNotEmpty) {
      final entry = customTeamPlayCount.entries.reduce((a, b) => a.value > b.value ? a : b);
      favoriteCustomTeamName = entry.key;
      favoriteCustomTeamPlayCount = entry.value;
    }

    String? mostSuccessfulCustomTeamName;
    int mostSuccessfulCustomTeamWinCount = 0;
    if (customTeamWinCount.isNotEmpty) {
      final entry = customTeamWinCount.entries.reduce((a, b) => a.value > b.value ? a : b);
      mostSuccessfulCustomTeamName = entry.key;
      mostSuccessfulCustomTeamWinCount = entry.value;
    }

    return {
      'soloWins': soloWins,
      'soloLosses': soloLosses,
      'teamWins': teamWins,
      'teamLosses': teamLosses,
      'favoriteTeammateUid': favoriteTeammateUid,
      'favoriteTeammatePlayCount': favoriteTeammatePlayCount,
      'mostSuccessfulTeammateUid': mostSuccessfulTeammateUid,
      'mostSuccessfulTeammateWinCount': mostSuccessfulTeammateWinCount,
      'favoriteCustomTeamName': favoriteCustomTeamName,
      'favoriteCustomTeamPlayCount': favoriteCustomTeamPlayCount,
      'mostSuccessfulCustomTeamName': mostSuccessfulCustomTeamName,
      'mostSuccessfulCustomTeamWinCount': mostSuccessfulCustomTeamWinCount,
    };
  }


  @override
  Widget build(BuildContext context) {
    final currentUserUid = FirebaseAuth.instance.currentUser?.uid;

    if (currentUserUid == null) {
      return const Scaffold(
        body: Center(child: Text("الرجاء تسجيل الدخول لعرض النتائج")),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('آخر النتائج'),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('matches')
            .where('players', arrayContains: currentUserUid)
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
            return _buildEmptyState(context);
          }

          final matches = snapshot.data!.docs;
          final stats = _calculatePersonalStats(matches, currentUserUid);

          return Column(
            children: [
              _buildStatsSection(stats),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 8.0),
                  itemCount: matches.length,
                  itemBuilder: (context, index) {
                    final matchDoc = matches[index];
                    final match = matchDoc.data() as Map<String, dynamic>;
                    
                    final int team1Score = (match['team1_score'] as num?)?.toInt() ?? 0;
                    final int team2Score = (match['team2_score'] as num?)?.toInt() ?? 0;
                    final String status = match['status'] as String? ?? 'غير معروف';
                    final List<String> team1PlayersUid = List<String>.from(match['team1_players_uid'] ?? []);
                    final List<String> team1Names = List<String>.from(match['team1_players_name'] ?? ['فريق 1']);
                    final List<String> team2Names = List<String>.from(match['team2_players_name'] ?? ['فريق 2']);
                    final String? team1CustomName = match['team1_custom_name'];
                    final String? team2CustomName = match['team2_custom_name'];
                    final int? team1ColorValue = match['team1_color'];
                    final int? team2ColorValue = match['team2_color'];

                    final bool isMyTeam1 = team1PlayersUid.contains(currentUserUid);
                    final myScore = isMyTeam1 ? team1Score : team2Score;
                    final opponentScore = isMyTeam1 ? team2Score : team1Score;

                    final bool isWinner = myScore > opponentScore;
                    final bool isDraw = myScore == opponentScore;

                    Color? cardBorderColor;
                    if (status == 'confirmed') {
                      cardBorderColor = isDraw ? Colors.amber.shade700 : (isWinner ? Colors.green.shade700 : Colors.red.shade700);
                    } else if (status == 'rejected' || status == 'disputed') {
                      cardBorderColor = Colors.grey.shade700;
                    }

                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                      shape: RoundedRectangleBorder(
                        side: BorderSide(color: cardBorderColor ?? Colors.transparent, width: 1.5),
                        borderRadius: BorderRadius.circular(15.0),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(15.0),
                        onTap: () {
                          Navigator.of(context).push(MaterialPageRoute(
                            builder: (ctx) => MatchDetailsScreen(matchId: matchDoc.id),
                          ));
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Column(
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  _buildTeamInfo(
                                    team1Names, 
                                    context, 
                                    customName: team1CustomName, 
                                    color: team1ColorValue != null ? Color(team1ColorValue) : null,
                                    isMyTeam: isMyTeam1
                                  ),
                                  Text(
                                    '$team1Score - $team2Score',
                                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: status == 'confirmed'
                                          ? Colors.white
                                          : Colors.grey[500],
                                    ),
                                  ),
                                  _buildTeamInfo(
                                    team2Names, 
                                    context, 
                                    customName: team2CustomName, 
                                    color: team2ColorValue != null ? Color(team2ColorValue) : null,
                                    isRightAligned: true, 
                                    isMyTeam: !isMyTeam1
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              _buildStatusChip(status),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: Colors.amber.shade700,
        onPressed: () {
          Navigator.of(context).push(MaterialPageRoute(
            builder: (ctx) => const AddMatchScreen(),
          ));
        },
        child: const Icon(Icons.add_rounded , color: Colors.black),
      ),
    );
  }

  // [تعديل] واجهة عرض الإحصائيات لاستيعاب البيانات الجديدة
  Widget _buildStatsSection(Map<String, dynamic> stats) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Card(
        elevation: 4,
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text("إحصائياتك الشخصية", style: Theme.of(context).textTheme.titleLarge, textAlign: TextAlign.center),
              const Divider(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _StatItem(label: 'فوز فردي', value: stats['soloWins'].toString(), color: Colors.green.shade400),
                  _StatItem(label: 'خسارة فردي', value: stats['soloLosses'].toString(), color: Colors.red.shade400),
                  _StatItem(label: 'فوز جماعي', value: stats['teamWins'].toString(), color: Colors.blue.shade400),
                  _StatItem(label: 'خسارة جماعي', value: stats['teamLosses'].toString(), color: Colors.orange.shade400),
                ],
              ),
              const SizedBox(height: 16),
              if (stats['favoriteTeammateUid'] != null)
                _buildTeammateStat(
                  label: "الأكثر لعبًا معه:",
                  uid: stats['favoriteTeammateUid'],
                  count: stats['favoriteTeammatePlayCount'],
                  suffix: "مباراة",
                  icon: Icons.people_alt_rounded
                ),
              if (stats['mostSuccessfulTeammateUid'] != null)
                 _buildTeammateStat(
                  label: "الأكثر فوزًا معه:",
                  uid: stats['mostSuccessfulTeammateUid'],
                  count: stats['mostSuccessfulTeammateWinCount'],
                  suffix: "فوز",
                  icon: Icons.emoji_events_rounded
                ),
              // [جديد] عرض إحصائيات الفرق المخصصة
              if (stats['favoriteCustomTeamName'] != null)
                _buildCustomTeamStat(
                  label: "الفريق الأكثر لعبًا به فرديًا:",
                  teamName: stats['favoriteCustomTeamName'],
                  count: stats['favoriteCustomTeamPlayCount'],
                  suffix: "مباراة",
                  icon: Icons.shield_rounded
                ),
              if (stats['mostSuccessfulCustomTeamName'] != null)
                _buildCustomTeamStat(
                  label: "الفريق الأكثر فوزًا به فرديًا:",
                  teamName: stats['mostSuccessfulCustomTeamName'],
                  count: stats['mostSuccessfulCustomTeamWinCount'],
                  suffix: "فوز",
                  icon: Icons.star_rounded
                ),
            ],
          ),
        ),
      ),
    );
  }
  
  // [تعديل] واجهة عرض إحصائيات الزميل لإضافة العدد
  Widget _buildTeammateStat({required String label, required String uid, required int count, required String suffix, required IconData icon}) {
    return FutureBuilder<String>(
      future: _getUserName(uid),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 8.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: Colors.amber),
              const SizedBox(width: 8),
              Text(label, style: const TextStyle(fontSize: 14, color: Colors.white70)),
              const SizedBox(width: 8),
              Text(
                '${snapshot.data!} (${count.toString()} $suffix)',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
              ),
            ],
          ),
        );
      },
    );
  }

  // [جديد] واجهة عرض إحصائيات الفريق المخصص
  Widget _buildCustomTeamStat({required String label, required String teamName, required int count, required String suffix, required IconData icon}) {
    return Padding(
      padding: const EdgeInsets.only(top: 8.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 18, color: Colors.cyan),
          const SizedBox(width: 8),
          Text(label, style: const TextStyle(fontSize: 14, color: Colors.white70)),
          const SizedBox(width: 8),
          Text(
            '$teamName (${count.toString()} $suffix)',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  Widget _StatItem({required String label, required String value, required Color color}) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: color),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: const TextStyle(fontSize: 12),
        ),
      ],
    );
  }

  Widget _buildTeamInfo(List<String> names, BuildContext context, {String? customName, Color? color, bool isRightAligned = false, bool isMyTeam = false}) {
    final hasCustomName = customName != null && customName.isNotEmpty;
    
    final customNameColor = color ?? Colors.amber;
    final playerNameStyle = TextStyle(
      fontSize: hasCustomName ? 14 : 18,
      fontWeight: hasCustomName ? FontWeight.normal : FontWeight.bold,
      color: hasCustomName ? Colors.white70 : (isMyTeam ? Theme.of(context).colorScheme.secondary : Colors.white),
    );

    return Expanded(
      child: Column(
        crossAxisAlignment: isRightAligned ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          if (hasCustomName)
            Text(
              customName,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: customNameColor,
              ),
              textAlign: isRightAligned ? TextAlign.end : TextAlign.start,
            ),
          ...names.map((name) => Padding(
            padding: const EdgeInsets.only(top: 4.0),
            child: Text(
              name,
              style: playerNameStyle,
              textAlign: isRightAligned ? TextAlign.end : TextAlign.start,
            ),
          )).toList(),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.emoji_events_outlined,
            size: 100,
            color: Colors.grey[700],
          ),
          const SizedBox(height: 20),
          Text(
            'لا توجد نتائج بعد',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            'ابدأ اللعب وأضف نتيجتك الأولى!',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16, color: Colors.grey[500]),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusChip(String status) {
    Color color;
    String label;
    IconData icon;

    switch (status) {
      case 'pending':
        color = Colors.orange.shade800;
        label = 'بانتظار الموافقة';
        icon = Icons.hourglass_top_rounded;
        break;
      case 'confirmed':
        color = Colors.green.shade800;
        label = 'متفق عليها';
        icon = Icons.check_circle_outline_rounded;
        break;
      case 'disputed':
        color = Colors.red.shade800;
        label = 'معترض عليها';
        icon = Icons.gavel_rounded;
        break;
      case 'rejected':
        color = Colors.grey.shade800;
        label = 'مرفوضة';
        icon = Icons.cancel_rounded;
        break;
      default:
        color = Colors.grey.shade700;
        label = 'غير معروف';
        icon = Icons.help_outline_rounded;
    }

    return Chip(
      avatar: Icon(icon, color: Colors.white, size: 18),
      label: Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      backgroundColor: color,
      padding: const EdgeInsets.symmetric(horizontal: 8),
    );
  }
}
