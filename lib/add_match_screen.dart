import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'dart:async';

class AddMatchScreen extends StatefulWidget {
  final String? matchId;
  final Map<String, dynamic>? initialData;

  const AddMatchScreen({super.key, this.matchId, this.initialData});

  @override
  State<AddMatchScreen> createState() => _AddMatchScreenState();
}

enum MatchType { solo, duo, twoVsOne, threeVsOne }

class _AddMatchScreenState extends State<AddMatchScreen> {
  final _formKey = GlobalKey<FormState>();

  // State variables
  MatchType _matchType = MatchType.solo;
  String? _myTeamMate1Uid;
  String? _myTeamMate2Uid;
  String? _opponent1Uid;
  String? _opponent2Uid;
  String? _opponent3Uid;

  final _myTeamNameController = TextEditingController();
  final _opponentTeamNameController = TextEditingController();
  Color? _team1Color;
  Color? _team2Color;
  bool _amITheOne = false;

  final _myTeamScoreController = TextEditingController();
  final _opponentTeamScoreController = TextEditingController();

  List<Map<String, dynamic>> _friends = [];
  bool _isLoading = true;
  String? _myDisplayName;
  String? _myUid;

  bool get _isEditMode => widget.matchId != null;

  @override
  void initState() {
    super.initState();
    _initializeScreen();
  }

  Future<void> _initializeScreen() async {
    await _fetchFriendsAndMyData();
    if (_isEditMode && widget.initialData != null) {
      _populateFormForEdit(widget.initialData!);
    }
    if (mounted) {
      setState(() {
        _isLoading = false;
      });
    }
  }

  @override
  void dispose() {
    _myTeamScoreController.dispose();
    _opponentTeamScoreController.dispose();
    _myTeamNameController.dispose();
    _opponentTeamNameController.dispose();
    super.dispose();
  }

  void _showInfoDialog(String title, String content, {bool isError = false}) {
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(content),
        actions: [
          TextButton(
            child: const Text('حسنًا'),
            onPressed: () => Navigator.of(ctx).pop(),
          ),
        ],
      ),
    );
  }

  Future<void> _fetchFriendsAndMyData() async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) return;
    _myUid = currentUser.uid;

    final firestore = FirebaseFirestore.instance;
    final userDoc = await firestore.collection('users').doc(currentUser.uid).get();

    if (!userDoc.exists || !mounted) return;

    final myData = userDoc.data();
    _myDisplayName = myData?['displayName'] ?? myData?['username'];

    final List<dynamic> friendUids = myData?['friends'] ?? [];
    if (friendUids.isEmpty) return;

    final friendsQuery = await firestore.collection('users').where(FieldPath.documentId, whereIn: friendUids).get();
    final List<Map<String, dynamic>> friendsData = friendsQuery.docs.map((doc) {
      final friendInfo = doc.data();
      return {
        'uid': doc.id,
        'displayName': friendInfo['displayName'] ?? friendInfo['username'] ?? 'اسم غير معروف',
      };
    }).toList();

    if (mounted) {
      setState(() {
        _friends = friendsData;
      });
    }
  }

  void _populateFormForEdit(Map<String, dynamic> data) {
    final typeString = data['match_type'] as String?;
    _matchType = MatchType.values.firstWhere((e) => e.toString().split('.').last == typeString?.replaceAll('v', 'Vs'), orElse: () => MatchType.solo);
    
    final List<String> team1Uids = List<String>.from(data['team1_players_uid'] ?? []);
    final List<String> team2Uids = List<String>.from(data['team2_players_uid'] ?? []);

    final bool amIInTeam1 = team1Uids.contains(_myUid);
    final myTeamUids = amIInTeam1 ? team1Uids : team2Uids;
    final opponentTeamUids = amIInTeam1 ? team2Uids : team1Uids;
    
    if (_matchType == MatchType.twoVsOne || _matchType == MatchType.threeVsOne) {
      _amITheOne = myTeamUids.length == 1;
    }

    _myTeamNameController.text = (amIInTeam1 ? data['team1_custom_name'] : data['team2_custom_name']) ?? '';
    _opponentTeamNameController.text = (amIInTeam1 ? data['team2_custom_name'] : data['team1_custom_name']) ?? '';
    
    // [Fix] Correctly assign colors based on whether I was in team1 or team2
    final colorForMyTeam = amIInTeam1 ? data['team1_color'] : data['team2_color'];
    final colorForOpponentTeam = amIInTeam1 ? data['team2_color'] : data['team1_color'];
    _team1Color = colorForMyTeam != null ? Color(colorForMyTeam) : null;
    _team2Color = colorForOpponentTeam != null ? Color(colorForOpponentTeam) : null;


    _myTeamScoreController.text = (amIInTeam1 ? data['team1_score'] : data['team2_score'] ?? 0).toString();
    _opponentTeamScoreController.text = (amIInTeam1 ? data['team2_score'] : data['team1_score'] ?? 0).toString();
    
    final myMates = myTeamUids.where((uid) => uid != _myUid).toList();
    
    _myTeamMate1Uid = myMates.isNotEmpty ? myMates[0] : null;
    _myTeamMate2Uid = myMates.length > 1 ? myMates[1] : null;

    _opponent1Uid = opponentTeamUids.isNotEmpty ? opponentTeamUids[0] : null;
    _opponent2Uid = opponentTeamUids.length > 1 ? opponentTeamUids[1] : null;
    _opponent3Uid = opponentTeamUids.length > 2 ? opponentTeamUids[2] : null;
  }


  Future<void> _submitMatch() async {
    if (!_formKey.currentState!.validate()) return;
    
    setState(() => _isLoading = true);

    try {
      final myTeamScore = int.parse(_myTeamScoreController.text.trim());
      final opponentTeamScore = int.parse(_opponentTeamScoreController.text.trim());

      List<String> team1Uids = [];
      List<String> team1Names = [];
      List<String> team2Uids = [];
      List<String> team2Names = [];
      
      int finalTeam1Score;
      int finalTeam2Score;
      
      String? finalTeam1Name = _myTeamNameController.text.trim();
      String? finalTeam2Name = _opponentTeamNameController.text.trim();
      Color? finalTeam1Color = _team1Color;
      Color? finalTeam2Color = _team2Color;

      String? getFriendName(String uid) => _friends.firstWhere((f) => f['uid'] == uid, orElse: () => {})['displayName'];

      switch (_matchType) {
        case MatchType.solo:
          team1Uids.add(_myUid!);
          team1Names.add(_myDisplayName!);
          team2Uids.add(_opponent1Uid!);
          team2Names.add(getFriendName(_opponent1Uid!)!);
          finalTeam1Score = myTeamScore;
          finalTeam2Score = opponentTeamScore;
          break;
        case MatchType.duo:
          team1Uids.addAll([_myUid!, _myTeamMate1Uid!]);
          team1Names.addAll([_myDisplayName!, getFriendName(_myTeamMate1Uid!)!]);
          team2Uids.addAll([_opponent1Uid!, _opponent2Uid!]);
          team2Names.addAll([getFriendName(_opponent1Uid!)!, getFriendName(_opponent2Uid!)!]);
          finalTeam1Score = myTeamScore;
          finalTeam2Score = opponentTeamScore;
          break;
        case MatchType.twoVsOne:
        case MatchType.threeVsOne:
          if (_amITheOne) {
            // I am the solo player, my team is Team 2
            team2Uids.add(_myUid!);
            team2Names.add(_myDisplayName!);
            if(_matchType == MatchType.twoVsOne) {
              team1Uids.addAll([_opponent1Uid!, _opponent2Uid!]);
              team1Names.addAll([getFriendName(_opponent1Uid!)!, getFriendName(_opponent2Uid!)!]);
            } else {
              team1Uids.addAll([_opponent1Uid!, _opponent2Uid!, _opponent3Uid!]);
              team1Names.addAll([getFriendName(_opponent1Uid!)!, getFriendName(_opponent2Uid!)!, getFriendName(_opponent3Uid!)!]);
            }
            finalTeam1Score = opponentTeamScore;
            finalTeam2Score = myTeamScore;
            // [Fix] Swap the custom names and colors to match the teams
            finalTeam1Name = _opponentTeamNameController.text.trim();
            finalTeam2Name = _myTeamNameController.text.trim();
            finalTeam1Color = _team2Color;
            finalTeam2Color = _team1Color;
          } else {
            // I am in the larger team, my team is Team 1
            team2Uids.add(_opponent1Uid!);
            team2Names.add(getFriendName(_opponent1Uid!)!);
            if(_matchType == MatchType.twoVsOne) {
              team1Uids.addAll([_myUid!, _myTeamMate1Uid!]);
              team1Names.addAll([_myDisplayName!, getFriendName(_myTeamMate1Uid!)!]);
            } else {
              team1Uids.addAll([_myUid!, _myTeamMate1Uid!, _myTeamMate2Uid!]);
              team1Names.addAll([_myDisplayName!, getFriendName(_myTeamMate1Uid!)!, getFriendName(_myTeamMate2Uid!)!]);
            }
            finalTeam1Score = myTeamScore;
            finalTeam2Score = opponentTeamScore;
          }
          break;
      }
      
      final allPlayers = (team1Uids + team2Uids).toSet().toList();
      
      final Map<String, String> playerResponses = {
        for (var p in allPlayers) p: (p == _myUid ? 'accepted' : 'pending')
      };

      final Map<String, dynamic> matchData = {
        'team1_score': finalTeam1Score,
        'team2_score': finalTeam2Score,
        'status': 'pending', 
        'requester_uid': _myUid,
        'timestamp': FieldValue.serverTimestamp(),
        'team1_custom_name': finalTeam1Name.isNotEmpty ? finalTeam1Name : null,
        'team2_custom_name': finalTeam2Name.isNotEmpty ? finalTeam2Name : null,
        'team1_color': finalTeam1Color?.value,
        'team2_color': finalTeam2Color?.value,
        'match_type': _matchType.toString().split('.').last.replaceAll('Vs', 'v'),
        'team1_players_uid': team1Uids,
        'team1_players_name': team1Names,
        'team2_players_uid': team2Uids,
        'team2_players_name': team2Names,
        'players': allPlayers,
        'player_responses': playerResponses,
      };

      final collection = FirebaseFirestore.instance.collection('matches');
      if (_isEditMode) {
        matchData['status'] = 'pending';
        matchData['player_responses'] = playerResponses;
        matchData.remove('dispute_details');
        matchData.remove('dispute_thread'); // Remove old and new dispute fields

        await collection.doc(widget.matchId).update(matchData);
        if (mounted) {
          int popCount = 0;
          Navigator.of(context).popUntil((_) => popCount++ >= 2);
          _showInfoDialog('تم التعديل', 'تم تعديل النتيجة، وبانتظار موافقة الجميع مرة أخرى.');
        }
      } else {
        await collection.add(matchData);
        if (mounted) {
          Navigator.of(context).pop();
          _showInfoDialog('تم بنجاح', 'تم إرسال النتيجة وبانتظار موافقة جميع اللاعبين.');
        }
      }
    } catch (e) {
      if (mounted) _showInfoDialog('حدث خطأ', "فشل العملية: ${e.toString()}", isError: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _pickColor(int teamNumber) {
    final List<Color> colorPalette = [
      Colors.red.shade600, Colors.pink.shade400, Colors.purple.shade600, Colors.deepPurple.shade600,
      Colors.indigo.shade600, Colors.blue.shade700, Colors.lightBlue.shade500, Colors.cyan.shade600,
      Colors.teal.shade600, Colors.green.shade700, Colors.lightGreen.shade600, Colors.lime.shade600,
      Colors.yellow.shade700, Colors.amber.shade700, Colors.orange.shade800, Colors.deepOrange.shade700,
      Colors.brown.shade600, Colors.grey.shade700, Colors.blueGrey.shade600, Colors.black,
      Colors.white,
    ];

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('اختر لون الفريق'),
        content: SizedBox(
          width: double.maxFinite,
          child: GridView.builder(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 5),
            itemCount: colorPalette.length,
            shrinkWrap: true,
            itemBuilder: (context, index) {
              final color = colorPalette[index];
              return GestureDetector(
                onTap: () {
                  setState(() {
                    if (teamNumber == 1) _team1Color = color;
                    else _team2Color = color;
                  });
                  Navigator.of(context).pop();
                },
                child: Container(
                  margin: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    border: Border.all(color: color == Colors.white ? Colors.black : Colors.white, width: 2),
                  ),
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
               setState(() {
                  if (teamNumber == 1) _team1Color = null;
                  else _team2Color = null;
                });
               Navigator.of(context).pop();
            },
            child: const Text('إزالة اللون'),
          ),
        ],
      ),
    );
  }

  Widget _buildFriendDropdown({
    required String hint,
    required String? selectedValue,
    required ValueChanged<String?> onChanged,
    required List<String> excludedUids,
  }) {
    final availableFriends = _friends.where((f) => !excludedUids.contains(f['uid'])).toList();
    return DropdownButtonFormField<String>(
      value: selectedValue,
      hint: Text(hint),
      isExpanded: true,
      items: availableFriends.map<DropdownMenuItem<String>>((friend) {
        return DropdownMenuItem<String>(
          value: friend['uid'],
          child: Text(friend['displayName']),
        );
      }).toList(),
      onChanged: onChanged,
      validator: (value) => value == null ? 'مطلوب' : null,
      decoration: const InputDecoration(border: OutlineInputBorder()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_isEditMode ? 'تعديل النتيجة' : 'إضافة نتيجة جديدة')),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _friends.isEmpty && !_isEditMode
              ? const Center(child: Text('يجب أن يكون لديك أصدقاء أولاً لإضافة نتيجة.', textAlign: TextAlign.center))
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(16.0),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SegmentedButton<MatchType>(
                          segments: const <ButtonSegment<MatchType>>[
                            ButtonSegment<MatchType>(value: MatchType.solo, label: Text('1 ضد 1'), icon: Icon(Icons.person)),
                            ButtonSegment<MatchType>(value: MatchType.duo, label: Text('2 ضد 2'), icon: Icon(Icons.people)),
                            ButtonSegment<MatchType>(value: MatchType.twoVsOne, label: Text('2 ضد 1'), icon: Icon(Icons.group_add)),
                            ButtonSegment<MatchType>(value: MatchType.threeVsOne, label: Text('3 ضد 1'), icon: Icon(Icons.groups)),
                          ],
                          selected: {_matchType},
                          onSelectionChanged: (Set<MatchType> newSelection) {
                            setState(() {
                              _matchType = newSelection.first;
                              _myTeamMate1Uid = null;
                              _myTeamMate2Uid = null;
                              _opponent1Uid = null;
                              _opponent2Uid = null;
                              _opponent3Uid = null;
                              _amITheOne = false;
                            });
                          },
                        ),
                        const SizedBox(height: 24),
                        
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16.0),
                            child: Column(
                              children: [
                                Text("أسماء وألوان الفرق (اختياري)", style: Theme.of(context).textTheme.titleMedium),
                                const SizedBox(height: 16),
                                Row(
                                  children: [
                                    Expanded(child: TextFormField(controller: _myTeamNameController, decoration: const InputDecoration(labelText: 'اسم فريقي'))),
                                    const SizedBox(width: 8),
                                    _buildColorPickerButton(1),
                                  ],
                                ),
                                const SizedBox(height: 16),
                                Row(
                                  children: [
                                    Expanded(child: TextFormField(controller: _opponentTeamNameController, decoration: const InputDecoration(labelText: 'اسم فريق الخصم'))),
                                    const SizedBox(width: 8),
                                    _buildColorPickerButton(2),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),

                        if (_matchType == MatchType.solo) _buildSoloForm(),
                        if (_matchType == MatchType.duo) _buildDuoForm(),
                        if (_matchType == MatchType.twoVsOne) _buildTwoVsOneForm(),
                        if (_matchType == MatchType.threeVsOne) _buildThreeVsOneForm(),
                        
                        const SizedBox(height: 24),
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16.0),
                            child: Row(
                              children: [
                                Expanded(child: TextFormField(controller: _myTeamScoreController, decoration: const InputDecoration(labelText: 'نتيجة فريقي'), keyboardType: TextInputType.number, validator: (v) => v!.isEmpty ? 'مطلوب' : null)),
                                const SizedBox(width: 16),
                                Expanded(child: TextFormField(controller: _opponentTeamScoreController, decoration: const InputDecoration(labelText: 'نتيجة الخصم'), keyboardType: TextInputType.number, validator: (v) => v!.isEmpty ? 'مطلوب' : null)),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 40),
                        ElevatedButton.icon(
                          onPressed: _isLoading ? null : _submitMatch,
                          icon: const Icon(Icons.send_rounded),
                          label: Text(_isEditMode ? 'حفظ التعديلات' : 'إرسال النتيجة'),
                          style: ElevatedButton.styleFrom(minimumSize: const Size(double.infinity, 50)),
                        ),
                      ],
                    ),
                  ),
                ),
    );
  }

  Widget _buildColorPickerButton(int teamNumber) {
    // [Fix] Simplified logic. Picker 1 controls color 1, Picker 2 controls color 2.
    // The submission logic will handle swapping if necessary.
    final color = teamNumber == 1 ? _team1Color : _team2Color;

    return GestureDetector(
      onTap: () => _pickColor(teamNumber),
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: color ?? Colors.grey[700],
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white54),
        ),
        child: color == null ? const Icon(Icons.color_lens_outlined, size: 20) : null,
      ),
    );
  }

  Widget _buildSoloForm() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('فريقي', style: Theme.of(context).textTheme.titleMedium),
            ListTile(leading: const Icon(Icons.person), title: Text(_myDisplayName ?? 'أنت')),
            const Divider(height: 20),
            Text('الخصم', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            _buildFriendDropdown(
              hint: 'اختر الخصم',
              selectedValue: _opponent1Uid,
              onChanged: (value) => setState(() => _opponent1Uid = value),
              excludedUids: [],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDuoForm() {
    List<String> excludedForTeamMate = [_opponent1Uid, _opponent2Uid].where((uid) => uid != null).cast<String>().toList();
    List<String> excludedForOpp1 = [_myTeamMate1Uid, _opponent2Uid].where((uid) => uid != null).cast<String>().toList();
    List<String> excludedForOpp2 = [_myTeamMate1Uid, _opponent1Uid].where((uid) => uid != null).cast<String>().toList();

    return Column(
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('فريقي', style: Theme.of(context).textTheme.titleMedium),
                ListTile(leading: const Icon(Icons.person), title: Text(_myDisplayName ?? 'أنت')),
                const SizedBox(height: 8),
                _buildFriendDropdown(
                  hint: 'اختر زميلك في الفريق',
                  selectedValue: _myTeamMate1Uid,
                  onChanged: (value) => setState(() => _myTeamMate1Uid = value),
                  excludedUids: excludedForTeamMate,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('فريق الخصم', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                _buildFriendDropdown(
                  hint: 'اختر الخصم الأول',
                  selectedValue: _opponent1Uid,
                  onChanged: (value) => setState(() => _opponent1Uid = value),
                  excludedUids: excludedForOpp1,
                ),
                const SizedBox(height: 16),
                _buildFriendDropdown(
                  hint: 'اختر الخصم الثاني',
                  selectedValue: _opponent2Uid,
                  onChanged: (value) => setState(() => _opponent2Uid = value),
                  excludedUids: excludedForOpp2,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTwoVsOneForm() {
    return Column(
      children: [
        SwitchListTile(
          title: const Text('هل أنت اللاعب الواحد؟'),
          value: _amITheOne,
          onChanged: (bool value) {
            setState(() {
              _amITheOne = value;
              _myTeamMate1Uid = null;
              _opponent1Uid = null;
              _opponent2Uid = null;
            });
          },
        ),
        const SizedBox(height: 16),
        if (_amITheOne)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('خصومك (فريق من 2)', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  _buildFriendDropdown(
                    hint: 'اختر الخصم الأول',
                    selectedValue: _opponent1Uid,
                    onChanged: (value) => setState(() => _opponent1Uid = value),
                    excludedUids: [_opponent2Uid].where((uid) => uid != null).cast<String>().toList(),
                  ),
                  const SizedBox(height: 16),
                  _buildFriendDropdown(
                    hint: 'اختر الخصم الثاني',
                    selectedValue: _opponent2Uid,
                    onChanged: (value) => setState(() => _opponent2Uid = value),
                    excludedUids: [_opponent1Uid].where((uid) => uid != null).cast<String>().toList(),
                  ),
                ],
              ),
            ),
          )
        else
          Column(
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('فريقك (2 لاعبين)', style: Theme.of(context).textTheme.titleMedium),
                      ListTile(leading: const Icon(Icons.person), title: Text(_myDisplayName ?? 'أنت')),
                      const SizedBox(height: 8),
                      _buildFriendDropdown(
                        hint: 'اختر زميلك',
                        selectedValue: _myTeamMate1Uid,
                        onChanged: (value) => setState(() => _myTeamMate1Uid = value),
                        excludedUids: [_opponent1Uid].where((uid) => uid != null).cast<String>().toList(),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('خصمك (1 لاعب)', style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 8),
                      _buildFriendDropdown(
                        hint: 'اختر الخصم',
                        selectedValue: _opponent1Uid,
                        onChanged: (value) => setState(() => _opponent1Uid = value),
                        excludedUids: [_myTeamMate1Uid].where((uid) => uid != null).cast<String>().toList(),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }

  Widget _buildThreeVsOneForm() {
     return Column(
      children: [
        SwitchListTile(
          title: const Text('هل أنت اللاعب الواحد؟'),
          value: _amITheOne,
          onChanged: (bool value) {
            setState(() {
              _amITheOne = value;
              _myTeamMate1Uid = null;
              _myTeamMate2Uid = null;
              _opponent1Uid = null;
              _opponent2Uid = null;
              _opponent3Uid = null;
            });
          },
        ),
        const SizedBox(height: 16),
        if (_amITheOne)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('خصومك (فريق من 3)', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  _buildFriendDropdown(
                    hint: 'اختر الخصم الأول',
                    selectedValue: _opponent1Uid,
                    onChanged: (value) => setState(() => _opponent1Uid = value),
                    excludedUids: [_opponent2Uid, _opponent3Uid].where((uid) => uid != null).cast<String>().toList(),
                  ),
                  const SizedBox(height: 16),
                  _buildFriendDropdown(
                    hint: 'اختر الخصم الثاني',
                    selectedValue: _opponent2Uid,
                    onChanged: (value) => setState(() => _opponent2Uid = value),
                    excludedUids: [_opponent1Uid, _opponent3Uid].where((uid) => uid != null).cast<String>().toList(),
                  ),
                   const SizedBox(height: 16),
                  _buildFriendDropdown(
                    hint: 'اختر الخصم الثالث',
                    selectedValue: _opponent3Uid,
                    onChanged: (value) => setState(() => _opponent3Uid = value),
                    excludedUids: [_opponent1Uid, _opponent2Uid].where((uid) => uid != null).cast<String>().toList(),
                  ),
                ],
              ),
            ),
          )
        else
          Column(
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('فريقك (3 لاعبين)', style: Theme.of(context).textTheme.titleMedium),
                      ListTile(leading: const Icon(Icons.person), title: Text(_myDisplayName ?? 'أنت')),
                      const SizedBox(height: 8),
                      _buildFriendDropdown(
                        hint: 'اختر زميلك الأول',
                        selectedValue: _myTeamMate1Uid,
                        onChanged: (value) => setState(() => _myTeamMate1Uid = value),
                        excludedUids: [_myTeamMate2Uid, _opponent1Uid].where((uid) => uid != null).cast<String>().toList(),
                      ),
                      const SizedBox(height: 16),
                      _buildFriendDropdown(
                        hint: 'اختر زميلك الثاني',
                        selectedValue: _myTeamMate2Uid,
                        onChanged: (value) => setState(() => _myTeamMate2Uid = value),
                        excludedUids: [_myTeamMate1Uid, _opponent1Uid].where((uid) => uid != null).cast<String>().toList(),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('خصمك (1 لاعب)', style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 8),
                      _buildFriendDropdown(
                        hint: 'اختر الخصم',
                        selectedValue: _opponent1Uid,
                        onChanged: (value) => setState(() => _opponent1Uid = value),
                        excludedUids: [_myTeamMate1Uid, _myTeamMate2Uid].where((uid) => uid != null).cast<String>().toList(),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }
}