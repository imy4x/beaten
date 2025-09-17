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
  bool _isStatsExpanded = false;
  final Set<String> _processedMatches = {}; // لمنع التحديثات المتكررة

  // يمكنك تغيير مدة الموافقة التلقائية من هنا بسهولة
  final _autoConfirmDuration = const Duration(days: 3);
  
  @override
  void dispose() {
    _processedMatches.clear(); // مسح القائمة عند الخروج من الشاشة
    super.dispose();
  }

  /// يتحقق من المباراة ويقوم بتحديث موافقات اللاعبين المعلقة وحالة المباراة إذا انتهت مدتها
  void _checkAndUpdateMatchStatus(DocumentSnapshot matchDoc) async {
    if (_processedMatches.contains(matchDoc.id)) {
      return;
    }

    final match = matchDoc.data() as Map<String, dynamic>;
    final status = match['status'] as String?;
    final timestamp = match['timestamp'] as Timestamp?;

    // التحقق فقط إذا كانت الحالة "معلقة" والتاريخ موجود
    if (status == 'pending' && timestamp != null) {
      final timeLimit = DateTime.now().subtract(_autoConfirmDuration);
      
      // إذا مر الوقت المحدد، قم بالموافقة التلقائية
      if (timestamp.toDate().isBefore(timeLimit)) {
        _processedMatches.add(matchDoc.id);
        
        final Map<String, dynamic> playerConfirmations = Map<String, dynamic>.from(match['player_responses'] ?? {});
        
        if (playerConfirmations.isEmpty) {
            _processedMatches.remove(matchDoc.id);
            return;
        }

        final updatedConfirmations = Map<String, dynamic>.from(playerConfirmations);
        bool needsUpdate = false;

        // المرور على كل اللاعبين وتغيير حالتهم من معلقة إلى موافق عليها
        playerConfirmations.forEach((uid, currentStatus) {
          if (currentStatus == 'pending') {
            updatedConfirmations[uid] = 'accepted';
            needsUpdate = true;
          }
        });

        // إذا كان هناك تحديثات، أرسلها إلى قاعدة البيانات
        if (needsUpdate) {
          try {
            // قم بتحديث موافقات اللاعبين وحالة المباراة في نفس الوقت
            await FirebaseFirestore.instance.collection('matches').doc(matchDoc.id).update({
              'player_responses': updatedConfirmations,
              'status': 'confirmed', // تحديث حالة المباراة الرئيسية
              'auto_confirmed': true, // حقل اختياري لتمييز الموافقة التلقائية
            });
            print("Match ${matchDoc.id} and player confirmations have been auto-updated.");
          } catch (e) {
            _processedMatches.remove(matchDoc.id);
            print("Failed to auto-update match ${matchDoc.id}: $e");
          }
        }
      }
    }
  }

  /// دالة لتشغيل الفحص على كل المباريات التي تصل من قاعدة البيانات
  void _runAutoConfirmCheckOnSnapshot(List<QueryDocumentSnapshot> matches) {
    // ابحث فقط عن المباريات المعلقة
    final pendingMatches = matches.where((doc) {
      final data = doc.data() as Map<String, dynamic>?;
      return data?['status'] == 'pending';
    });

    // قم بتشغيل دالة التحقق لكل مباراة معلقة
    for (final matchDoc in pendingMatches) {
      _checkAndUpdateMatchStatus(matchDoc);
    }
  }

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

  Map<String, dynamic> _calculatePersonalStats(List<QueryDocumentSnapshot> matches, String currentUserUid) {
    int soloWins = 0;
    int soloLosses = 0;
    int teamWins = 0;
    int teamLosses = 0;
    
    final Map<String, int> opponentPlayCount = {};
    final Map<String, int> opponentWinCount = {};
    final Map<String, int> teammatePlayCount = {};
    final Map<String, int> teammateWinCount = {};
    final Map<String, int> soloCustomTeamPlayCount = {};
    final Map<String, int> soloCustomTeamWinCount = {};
    final Map<String, int> groupCustomTeamPlayCount = {};
    final Map<String, int> groupCustomTeamWinCount = {};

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
      final opponentTeamUids = amIInTeam1 ? team2Uids : team1Uids;
      final String? myTeamCustomName = amIInTeam1 ? team1CustomName : team2CustomName;
      final bool isSolo = myTeamUids.length == 1 && opponentTeamUids.length == 1;
      
      final bool isWinner = amIInTeam1 ? (team1Score > team2Score) : (team2Score > team1Score);
      final bool isDraw = team1Score == team2Score;

      if (isDraw) continue;

      for (final opponentUid in opponentTeamUids) {
        opponentPlayCount[opponentUid] = (opponentPlayCount[opponentUid] ?? 0) + 1;
        if (isWinner) {
          opponentWinCount[opponentUid] = (opponentWinCount[opponentUid] ?? 0) + 1;
        }
      }

      if (isSolo) {
        if (isWinner) soloWins++; else soloLosses++;
        if (myTeamCustomName != null && myTeamCustomName.isNotEmpty) {
          soloCustomTeamPlayCount[myTeamCustomName] = (soloCustomTeamPlayCount[myTeamCustomName] ?? 0) + 1;
          if (isWinner) {
            soloCustomTeamWinCount[myTeamCustomName] = (soloCustomTeamWinCount[myTeamCustomName] ?? 0) + 1;
          }
        }
      } else {
        if (isWinner) teamWins++; else teamLosses++;
        
        final teammates = myTeamUids.where((uid) => uid != currentUserUid);
        for (final mateUid in teammates) {
          teammatePlayCount[mateUid] = (teammatePlayCount[mateUid] ?? 0) + 1;
          if (isWinner) {
            teammateWinCount[mateUid] = (teammateWinCount[mateUid] ?? 0) + 1;
          }
        }

        if (myTeamCustomName != null && myTeamCustomName.isNotEmpty) {
          groupCustomTeamPlayCount[myTeamCustomName] = (groupCustomTeamPlayCount[myTeamCustomName] ?? 0) + 1;
          if (isWinner) {
            groupCustomTeamWinCount[myTeamCustomName] = (groupCustomTeamWinCount[myTeamCustomName] ?? 0) + 1;
          }
        }
      }
    }

    String? getTopKey(Map<String, int> map) {
      if (map.isEmpty) return null;
      return map.entries.reduce((a, b) => a.value > b.value ? a : b).key;
    }

    final mostPlayedOpponentUid = getTopKey(opponentPlayCount);
    final mostWinsAgainstOpponentUid = getTopKey(opponentWinCount);
    final mostPlayedWithTeammateUid = getTopKey(teammatePlayCount);
    final mostWinsWithTeammateUid = getTopKey(teammateWinCount);
    final mostPlayedWithSoloCustomTeam = getTopKey(soloCustomTeamPlayCount);
    final mostWinsWithSoloCustomTeam = getTopKey(soloCustomTeamWinCount);
    final mostPlayedWithGroupCustomTeam = getTopKey(groupCustomTeamPlayCount);
    final mostWinsWithGroupCustomTeam = getTopKey(groupCustomTeamWinCount);

    return {
      'soloWins': soloWins,
      'soloLosses': soloLosses,
      'teamWins': teamWins,
      'teamLosses': teamLosses,
      'mostPlayedOpponentUid': mostPlayedOpponentUid,
      'mostPlayedOpponentCount': opponentPlayCount[mostPlayedOpponentUid] ?? 0,
      'mostWinsAgainstOpponentUid': mostWinsAgainstOpponentUid,
      'mostWinsAgainstOpponentCount': opponentWinCount[mostWinsAgainstOpponentUid] ?? 0,
      'mostPlayedWithTeammateUid': mostPlayedWithTeammateUid,
      'mostPlayedWithTeammateCount': teammatePlayCount[mostPlayedWithTeammateUid] ?? 0,
      'mostWinsWithTeammateUid': mostWinsWithTeammateUid,
      'mostWinsWithTeammateCount': teammateWinCount[mostWinsWithTeammateUid] ?? 0,
      'mostPlayedWithSoloCustomTeam': mostPlayedWithSoloCustomTeam,
      'mostPlayedWithSoloCustomTeamCount': soloCustomTeamPlayCount[mostPlayedWithSoloCustomTeam] ?? 0,
      'mostWinsWithSoloCustomTeam': mostWinsWithSoloCustomTeam,
      'mostWinsWithSoloCustomTeamCount': soloCustomTeamWinCount[mostWinsWithSoloCustomTeam] ?? 0,
      'mostPlayedWithGroupCustomTeam': mostPlayedWithGroupCustomTeam,
      'mostPlayedWithGroupCustomTeamCount': groupCustomTeamPlayCount[mostPlayedWithGroupCustomTeam] ?? 0,
      'mostWinsWithGroupCustomTeam': mostWinsWithGroupCustomTeam,
      'mostWinsWithGroupCustomTeamCount': groupCustomTeamWinCount[mostWinsWithGroupCustomTeam] ?? 0,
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
          
          // [تعديل] تشغيل الفحص التلقائي على البيانات الجديدة بشكل أكثر موثوقية
          _runAutoConfirmCheckOnSnapshot(matches);
          
          final pendingMatches = matches.where((doc) {
            final data = doc.data() as Map<String, dynamic>?;
            return data?['status'] == 'pending';
          }).toList();
          
          final otherMatches = matches.where((doc) {
            final data = doc.data() as Map<String, dynamic>?;
            return data?['status'] != 'pending';
          }).toList();

          final sortedMatches = [...pendingMatches, ...otherMatches];

          final stats = _calculatePersonalStats(matches, currentUserUid);

          return Column(
            children: [
              _buildStatsSection(stats),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 8.0),
                  itemCount: sortedMatches.length,
                  itemBuilder: (context, index) {
                    final matchDoc = sortedMatches[index];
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

  Widget _buildStatsSection(Map<String, dynamic> stats) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Card(
        elevation: 4,
        child: Column(
          children: [
            InkWell(
              onTap: () => setState(() => _isStatsExpanded = !_isStatsExpanded),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(15.0)),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text("إحصائياتك الشخصية", style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(width: 8),
                    Icon(_isStatsExpanded ? Icons.expand_less : Icons.expand_more),
                  ],
                ),
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeInOut,
              child: Container(
                child: !_isStatsExpanded
                    ? null
                    : Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Divider(height: 1),
                            const SizedBox(height: 16),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceAround,
                              children: [
                                _StatItem(label: 'فوز فردي', value: stats['soloWins'].toString(), color: Colors.green.shade400),
                                _StatItem(label: 'خسارة فردي', value: stats['soloLosses'].toString(), color: Colors.red.shade400),
                                _StatItem(label: 'فوز جماعي', value: stats['teamWins'].toString(), color: Colors.blue.shade400),
                                _StatItem(label: 'خسارة جماعي', value: stats['teamLosses'].toString(), color: Colors.orange.shade400),
                              ],
                            ),
                            const SizedBox(height: 20),
                            if (stats['mostPlayedOpponentUid'] != null)
                              _buildPlayerStat(
                                label: "أكثر من لعبت ضده:",
                                uid: stats['mostPlayedOpponentUid'],
                                count: stats['mostPlayedOpponentCount'],
                                suffix: "مباراة",
                                icon: Icons.person_search_rounded,
                                iconColor: Colors.red.shade300,
                              ),
                            if (stats['mostWinsAgainstOpponentUid'] != null)
                              _buildPlayerStat(
                                label: "أكثر من فزت عليه:",
                                uid: stats['mostWinsAgainstOpponentUid'],
                                count: stats['mostWinsAgainstOpponentCount'],
                                suffix: "فوز",
                                icon: Icons.military_tech_rounded,
                                iconColor: Colors.green.shade300,
                              ),
                            if (stats['mostPlayedWithTeammateUid'] != null)
                              _buildPlayerStat(
                                label: "أكثر من لعبت معه:",
                                uid: stats['mostPlayedWithTeammateUid'],
                                count: stats['mostPlayedWithTeammateCount'],
                                suffix: "مباراة",
                                icon: Icons.people_alt_rounded,
                                iconColor: Colors.blue.shade300,
                              ),
                            if (stats['mostWinsWithTeammateUid'] != null)
                              _buildPlayerStat(
                                label: "أكثر من فزت معه:",
                                uid: stats['mostWinsWithTeammateUid'],
                                count: stats['mostWinsWithTeammateCount'],
                                suffix: "فوز",
                                icon: Icons.emoji_events_rounded,
                                iconColor: Colors.amber.shade300,
                              ),
                            if (stats['mostPlayedWithSoloCustomTeam'] != null)
                              _buildCustomTeamStat(
                                label: "أكثر فريق فردي لعبت به:",
                                teamName: stats['mostPlayedWithSoloCustomTeam'],
                                count: stats['mostPlayedWithSoloCustomTeamCount'],
                                suffix: "مباراة",
                                icon: Icons.person_rounded
                              ),
                            if (stats['mostWinsWithSoloCustomTeam'] != null)
                              _buildCustomTeamStat(
                                label: "أكثر فريق فردي فزت به:",
                                teamName: stats['mostWinsWithSoloCustomTeam'],
                                count: stats['mostWinsWithSoloCustomTeamCount'],
                                suffix: "فوز",
                                icon: Icons.star_border_purple500_sharp
                              ),
                            if (stats['mostPlayedWithGroupCustomTeam'] != null)
                              _buildCustomTeamStat(
                                label: "أكثر فريق جماعي لعبت به:",
                                teamName: stats['mostPlayedWithGroupCustomTeam'],
                                count: stats['mostPlayedWithGroupCustomTeamCount'],
                                suffix: "مباراة",
                                icon: Icons.shield_rounded
                              ),
                            if (stats['mostWinsWithGroupCustomTeam'] != null)
                              _buildCustomTeamStat(
                                label: "أكثر فريق جماعي فزت به:",
                                teamName: stats['mostWinsWithGroupCustomTeam'],
                                count: stats['mostWinsWithGroupCustomTeamCount'],
                                suffix: "فوز",
                                icon: Icons.star_rounded
                              ),
                          ],
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
  
  Widget _buildPlayerStat({required String label, required String uid, required int count, required String suffix, required IconData icon, required Color iconColor}) {
    return FutureBuilder<String>(
      future: _getUserName(uid),
      builder: (context, snapshot) {
        if (!snapshot.hasData || (snapshot.data?.isEmpty ?? true)) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 12.0),
          child: Row(
            children: [
              Icon(icon, size: 20, color: iconColor),
              const SizedBox(width: 10),
              Text(label, style: const TextStyle(fontSize: 14, color: Colors.white70)),
              const Spacer(),
              Flexible(
                child: Text(
                  '${snapshot.data!} (${count.toString()} $suffix)',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildCustomTeamStat({required String label, required String teamName, required int count, required String suffix, required IconData icon}) {
    return Padding(
      padding: const EdgeInsets.only(top: 12.0),
      child: Row(
        children: [
          Icon(icon, size: 20, color: Colors.cyan),
          const SizedBox(width: 10),
          Text(label, style: const TextStyle(fontSize: 14, color: Colors.white70)),
          const Spacer(),
          Flexible(
            child: Text(
              '$teamName (${count.toString()} $suffix)',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
              overflow: TextOverflow.ellipsis,
            ),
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

