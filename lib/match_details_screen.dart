import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart' as intl;
import 'image_uploader_service.dart';
import 'add_match_screen.dart';
import 'dart:async';



class MatchDetailsScreen extends StatefulWidget {
  final String matchId;
  const MatchDetailsScreen({super.key, required this.matchId});

  @override
  State<MatchDetailsScreen> createState() => _MatchDetailsScreenState();
}

class _MatchDetailsScreenState extends State<MatchDetailsScreen> {
  final _reasonController = TextEditingController();
  XFile? _proofImage;

  bool _isUploading = false;
  bool _isDeleting = false;

  final Map<String, String> _userNamesCache = {};

  @override
  void dispose() {
    _reasonController.dispose();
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

  Future<String> _getUserName(String uid) async {
    if (_userNamesCache.containsKey(uid)) {
      return _userNamesCache[uid]!;
    }
    try {
      final userDoc =
          await FirebaseFirestore.instance.collection('users').doc(uid).get();
      final displayName = userDoc.data()?['displayName'] ?? 'لاعب غير معروف';
      if (mounted) {
        setState(() {
          _userNamesCache[uid] = displayName;
        });
      }
      return displayName;
    } catch (e) {
      return 'لاعب غير معروف';
    }
  }

  Future<void> _updatePlayerResponse(String response) async {
    final currentUserUid = FirebaseAuth.instance.currentUser!.uid;
    final matchRef =
        FirebaseFirestore.instance.collection('matches').doc(widget.matchId);

    setState(() => _isUploading = true);

    try {
      await FirebaseFirestore.instance.runTransaction((transaction) async {
        final snapshot = await transaction.get(matchRef);
        if (!snapshot.exists) throw Exception("Match does not exist!");

        final matchData = snapshot.data() as Map<String, dynamic>;
        final playerResponses =
            Map<String, String>.from(matchData['player_responses'] ?? {});

        playerResponses[currentUserUid] = response;

        final Map<String, dynamic> updates = {
          'player_responses': playerResponses,
        };

        final allAccepted =
            playerResponses.values.every((status) => status == 'accepted');
        if (allAccepted) {
          updates['status'] = 'confirmed';
        }

        transaction.update(matchRef, updates);
      });

      if (mounted) {
        _showInfoDialog('تم بنجاح', 'تم قبول طلب المباراة بنجاح!');
      }
    } catch (e) {
      if (mounted) _showInfoDialog('خطأ', e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  Future<void> _deleteMatch() async {
    setState(() => _isDeleting = true);
    try {
      await FirebaseFirestore.instance
          .collection('matches')
          .doc(widget.matchId)
          .delete();
      if (mounted) {
        _showInfoDialog('تم الحذف', 'تم حذف المباراة بنجاح.');
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted)
        _showInfoDialog('خطأ', 'فشل حذف المباراة: ${e.toString()}',
            isError: true);
    } finally {
      if (mounted) setState(() => _isDeleting = false);
    }
  }

  void _showDeleteConfirmationDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تأكيد الحذف'),
        content: const Text(
            'هل أنت متأكد من رغبتك في حذف هذه النتيجة؟ لا يمكن التراجع عن هذا الإجراء.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('إلغاء')),
          ElevatedButton(
            onPressed: _isDeleting
                ? null
                : () {
                    Navigator.of(ctx).pop();
                    _deleteMatch();
                  },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: _isDeleting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white))
                : const Text('حذف'),
          ),
        ],
      ),
    );
  }

  // [تصحيح] دالة تقديم الاعتراض الأولي لتتوافق مع القواعد الجديدة
  Future<void> _submitInitialDispute(
      Map<String, dynamic> disputeDetails) async {
    final currentUserUid = FirebaseAuth.instance.currentUser!.uid;
    final matchRef =
        FirebaseFirestore.instance.collection('matches').doc(widget.matchId);

    setState(() => _isUploading = true);
    try {
      await FirebaseFirestore.instance.runTransaction((transaction) async {
        final snapshot = await transaction.get(matchRef);
        if (!snapshot.exists) throw Exception("Match does not exist!");

        final matchData = snapshot.data() as Map<String, dynamic>;
        final playerResponses =
            Map<String, String>.from(matchData['player_responses'] ?? {});
        playerResponses[currentUserUid] = 'rejected';

        final Map<String, dynamic> updates = {
          'player_responses': playerResponses,
          'status': 'disputed',
          'dispute_details': disputeDetails, // الكتابة في هذا الحقل حسب القاعدة
        };

        transaction.update(matchRef, updates);
      });
      if (mounted) _showInfoDialog('تم بنجاح', 'تم إرسال الاعتراض بنجاح');
    } catch (e) {
      if (mounted) _showInfoDialog('خطأ', e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  // دالة إضافة رد على اعتراض (متوافقة مع القواعد)
  Future<void> _submitDisputeReply(Map<String, dynamic> replyDetails) async {
    setState(() => _isUploading = true);
    try {
      final matchRef =
          FirebaseFirestore.instance.collection('matches').doc(widget.matchId);
      await matchRef.update({
        'dispute_thread': FieldValue.arrayUnion([replyDetails])
      });
      if (mounted) _showInfoDialog('تم بنجاح', 'تم إرسال ردك بنجاح');
    } catch (e) {
      if (mounted) _showInfoDialog('خطأ', e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  Future<void> _handleDisputeSubmission(bool isResponse) async {
    if (_reasonController.text.trim().isEmpty) {
      _showInfoDialog('تنبيه', 'الرجاء كتابة سبب الاعتراض أو الرد.');
      return;
    }

    Navigator.of(context).pop();
    setState(() => _isUploading = true);

    try {
      String? imageUrl;
      if (_proofImage != null) {
        imageUrl = await ImageUploaderService.uploadImage(_proofImage!);
        if (imageUrl == null) throw Exception("فشل رفع الصورة");
      }

      final currentUser = FirebaseAuth.instance.currentUser!;
      final disputerName = await _getUserName(currentUser.uid);

      final details = {
        'disputer_uid': currentUser.uid,
        'disputer_name': disputerName,
        'reason': _reasonController.text.trim(),
        'proof_image_url': imageUrl,
        'timestamp': Timestamp.now(),
      };

      if (isResponse) {
        await _submitDisputeReply(details);
      } else {
        await _submitInitialDispute(details);
      }
    } catch (e) {
      if (mounted) _showInfoDialog('خطأ', e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  void _showDisputeDialog({required bool isResponse}) {
    _proofImage = null;
    _reasonController.clear();
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (context, setDialogState) {
        return AlertDialog(
          title:
              Text(isResponse ? 'الرد على الاعتراض' : 'الاعتراض على النتيجة'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                  controller: _reasonController,
                  decoration: InputDecoration(
                      labelText: isResponse
                          ? 'اكتب ردك هنا (إجباري)'
                          : 'سبب الاعتراض (إجباري)'),
                  maxLines: 3),
              const SizedBox(height: 16),
              const Text("إرفاق صورة دليل (اختياري)",
                  style: TextStyle(fontSize: 14, color: Colors.grey)),
              const SizedBox(height: 8),
              _proofImage == null
                  ? OutlinedButton.icon(
                      onPressed: () async {
                        final image = await ImageUploaderService.pickImage();
                        if (image != null)
                          setDialogState(() => _proofImage = image);
                      },
                      icon: const Icon(Icons.attach_file),
                      label: const Text('اختيار صورة'),
                    )
                  : Column(children: [
                      ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.file(File(_proofImage!.path),
                              height: 150, fit: BoxFit.cover)),
                      TextButton(
                          onPressed: () =>
                              setDialogState(() => _proofImage = null),
                          child: const Text('تغيير الصورة'))
                    ]),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('إلغاء')),
            ElevatedButton(
              onPressed: _isUploading
                  ? null
                  : () => _handleDisputeSubmission(isResponse),
              child: _isUploading
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(isResponse ? 'إرسال الرد' : 'إرسال الاعتراض'),
            ),
          ],
        );
      }),
    );
  }

  void _showImageFullScreen(String imageUrl) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(10),
        child: GestureDetector(
          onTap: () => Navigator.of(context).pop(),
          child: InteractiveViewer(
            child: Image.network(imageUrl,
                fit: BoxFit.contain,
                loadingBuilder: (context, child, progress) => progress == null
                    ? child
                    : const Center(child: CircularProgressIndicator()),
                errorBuilder: (context, error, stackTrace) => const Center(
                    child: Icon(Icons.error_outline,
                        color: Colors.red, size: 50))),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentUserUid = FirebaseAuth.instance.currentUser!.uid;
    return Scaffold(
      appBar: AppBar(title: const Text('تفاصيل المباراة')),
      body: StreamBuilder<DocumentSnapshot>(
        stream: FirebaseFirestore.instance
            .collection('matches')
            .doc(widget.matchId)
            .snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData)
            return const Center(child: CircularProgressIndicator());
          if (!snapshot.data!.exists)
            return const Center(child: Text('المباراة غير موجودة.'));

          final match = snapshot.data!.data() as Map<String, dynamic>;
          final status = match['status'];
          final playerResponses =
              Map<String, String>.from(match['player_responses'] ?? {});
          final myResponse = playerResponses[currentUserUid];
          final amIRequester = match['requester_uid'] == currentUserUid;
        
          final timestamp = match['timestamp'] as Timestamp?;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              children: [
                _buildMatchResultCard(match),
                const SizedBox(height: 20),
                if (status == 'pending' && timestamp != null) ...[
                  CountdownTimerWidget(creationTimestamp: timestamp),
                  const SizedBox(height: 10),
                ],
                if (_isUploading)
                  const Center(
                      child: Padding(
                          padding: EdgeInsets.all(16.0),
                          child: CircularProgressIndicator())),
                if (!_isUploading) ...[
                  if (status == 'pending' && myResponse == 'pending')
                    _buildPendingActions(),
                  if (status == 'disputed') _buildDisputedActions(),
                  if (status == 'pending' && amIRequester)
                    _buildRequesterPendingActions(match),
                  if (status == 'pending' || status == 'disputed')
                    _buildPlayerResponsesCard(playerResponses),
                  if (status == 'confirmed')
                    _buildStatusInfo('النتيجة مؤكدة ومتفق عليها',
                        Icons.check_circle_outline_rounded, Colors.green),
                  if (status == 'disputed') _buildDisputeThread(match),
                  if (status == 'rejected')
                    _buildStatusInfo(
                        'تم رفض المباراة', Icons.cancel_outlined, Colors.grey),
                ]
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildRequesterPendingActions(Map<String, dynamic> matchData) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20.0),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () {
                Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => AddMatchScreen(
                    matchId: widget.matchId,
                    initialData: matchData,
                  ),
                ));
              },
              icon: const Icon(Icons.edit_rounded),
              label: const Text('تعديل'),
              style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.amber,
                  side: const BorderSide(color: Colors.amber)),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _showDeleteConfirmationDialog,
              icon: const Icon(Icons.delete_forever_rounded),
              label: const Text('حذف'),
              style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.red,
                  side: const BorderSide(color: Colors.red)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPendingActions() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20.0),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
        Expanded(
            child: ElevatedButton.icon(
                onPressed: () => _updatePlayerResponse('accepted'),
                icon: const Icon(Icons.check_rounded),
                label: const Text('موافقة'),
                style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green.shade700,
                    padding: const EdgeInsets.symmetric(vertical: 12)))),
        const SizedBox(width: 16),
        Expanded(
            child: ElevatedButton.icon(
                onPressed: () => _showDisputeDialog(isResponse: false),
                icon: const Icon(Icons.gavel_rounded),
                label: const Text('اعتراض'),
                style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red.shade700,
                    padding: const EdgeInsets.symmetric(vertical: 12)))),
      ]),
    );
  }

  Widget _buildDisputedActions() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20.0),
      child: ElevatedButton.icon(
        onPressed: () => _showDisputeDialog(isResponse: true),
        icon: const Icon(Icons.add_comment_rounded),
        label: const Text('إضافة رد على الاعتراض'),
        style: ElevatedButton.styleFrom(
            minimumSize: const Size(double.infinity, 45)),
      ),
    );
  }

  Widget _buildStatusInfo(String text, IconData icon, Color color) {
    return Card(
      color: color.withOpacity(0.2),
      child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, color: color),
            const SizedBox(width: 10),
            Text(text,
                style: TextStyle(
                    fontSize: 16, color: color, fontWeight: FontWeight.bold)),
          ])),
    );
  }

  Widget _buildPlayerResponsesCard(Map<String, String> responses) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text("حالة موافقة اللاعبين",
                style: Theme.of(context).textTheme.titleMedium,
                textAlign: TextAlign.center),
            const Divider(height: 20),
            ...responses.entries.map((entry) {
              final uid = entry.key;
              final status = entry.value;
              return FutureBuilder<String>(
                future: _getUserName(uid),
                builder: (context, snapshot) {
                  return ListTile(
                    leading: _getStatusIcon(status),
                    title: Text(snapshot.data ?? '...'),
                    trailing: Text(_getStatusText(status),
                        style: TextStyle(
                            color: _getStatusColor(status),
                            fontWeight: FontWeight.bold)),
                  );
                },
              );
            }).toList(),
          ],
        ),
      ),
    );
  }

  Icon _getStatusIcon(String status) {
    switch (status) {
      case 'accepted':
        return Icon(Icons.check_circle_outline, color: Colors.green.shade400);
      case 'rejected':
        return Icon(Icons.gavel_rounded, color: Colors.red.shade400);
      case 'pending':
      default:
        return Icon(Icons.hourglass_top_rounded, color: Colors.orange.shade400);
    }
  }

  String _getStatusText(String status) {
    switch (status) {
      case 'accepted':
        return 'موافق';
      case 'rejected':
        return 'معترض';
      case 'pending':
      default:
        return 'بانتظار الرد';
    }
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'accepted':
        return Colors.green.shade400;
      case 'rejected':
        return Colors.red.shade400;
      case 'pending':
      default:
        return Colors.orange.shade400;
    }
  }

  // [تصحيح] واجهة عرض الاعتراضات لتقرأ من الحقول الصحيحة
  Widget _buildDisputeThread(Map<String, dynamic> match) {
    final initialDispute = match['dispute_details'] as Map<String, dynamic>?;
    final disputeReplies =
        List<Map<String, dynamic>>.from(match['dispute_thread'] ?? []);

    final allMessages = [
      if (initialDispute != null) initialDispute,
      ...disputeReplies,
    ];

    if (allMessages.isEmpty) {
      return _buildStatusInfo(
          'تم الاعتراض على النتيجة', Icons.gavel_rounded, Colors.red);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: allMessages.asMap().entries.map((entry) {
        final index = entry.key;
        final disputeData = entry.value;

        final bool isFirstDispute = index == 0;
        final disputerName = disputeData['disputer_name'] ?? 'لاعب';
        final reason = disputeData['reason'] ?? 'لا يوجد سبب';
        final imageUrl = disputeData['proof_image_url'];
        final timestamp = (disputeData['timestamp'] as Timestamp?)?.toDate();

        return Card(
          color: isFirstDispute
              ? Colors.red.withOpacity(0.25)
              : Colors.red.withOpacity(0.15),
          margin: const EdgeInsets.only(bottom: 12),
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isFirstDispute
                      ? 'اعتراض من "$disputerName"'
                      : 'رد من "$disputerName"',
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: isFirstDispute
                          ? Colors.red.shade200
                          : Colors.red.shade300),
                ),
                if (timestamp != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4.0),
                    child: Text(
                        intl.DateFormat.yMMMMEEEEd('ar')
                            .add_jm()
                            .format(timestamp),
                        style:
                            const TextStyle(color: Colors.grey, fontSize: 12)),
                  ),
                const Divider(height: 20),
                Text.rich(TextSpan(
                    style: const TextStyle(fontSize: 16, height: 1.5),
                    children: [
                      TextSpan(
                          text: isFirstDispute ? 'السبب: ' : 'الرد: ',
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                      TextSpan(text: reason),
                    ])),
                if (imageUrl != null) ...[
                  const SizedBox(height: 16),
                  Center(
                    child: InkWell(
                      onTap: () => _showImageFullScreen(imageUrl),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.network(
                          imageUrl,
                          height: 200,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          loadingBuilder: (context, child, progress) =>
                              progress == null
                                  ? child
                                  : const Center(
                                      child: CircularProgressIndicator()),
                          errorBuilder: (context, error, stackTrace) =>
                              Container(
                            height: 200,
                            color: Colors.grey[800],
                            child: const Center(
                                child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                  Icon(Icons.error_outline,
                                      color: Colors.red, size: 40),
                                  SizedBox(height: 8),
                                  Text("فشل تحميل الصورة",
                                      textAlign: TextAlign.center),
                                ])),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildMatchResultCard(Map<String, dynamic> match) {
    final team1Names = List<String>.from(match['team1_players_name'] ?? []);
    final team2Names = List<String>.from(match['team2_players_name'] ?? []);
    final team1Score = (match['team1_score'] as num?)?.toInt() ?? 0;
    final team2Score = (match['team2_score'] as num?)?.toInt() ?? 0;
    final matchType = match['match_type'] as String? ?? 'غير معروف';
    final team1CustomName = match['team1_custom_name'] as String?;
    final team2CustomName = match['team2_custom_name'] as String?;
    final team1ColorValue = match['team1_color'] as int?;
    final team2ColorValue = match['team2_color'] as int?;
    final requesterUid = match['requester_uid'] as String;
    final timestamp = (match['timestamp'] as Timestamp?)?.toDate();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          children: [
            Text(_getLocalizedMatchType(matchType),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold, color: Colors.grey[400])),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                    child: _buildTeamInfo(team1Names,
                        customName: team1CustomName,
                        color: team1ColorValue != null
                            ? Color(team1ColorValue)
                            : null)),
                const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8.0),
                    child: Text('ضد',
                        style: TextStyle(fontSize: 16, color: Colors.grey))),
                Expanded(
                    child: _buildTeamInfo(team2Names,
                        customName: team2CustomName,
                        color: team2ColorValue != null
                            ? Color(team2ColorValue)
                            : null,
                        isRightAligned: true)),
              ],
            ),
            const Divider(height: 30),
            Text('$team1Score - $team2Score',
                style:
                    const TextStyle(fontSize: 48, fontWeight: FontWeight.bold)),
            const SizedBox(height: 15),
            FutureBuilder<String>(
              future: _getUserName(requesterUid),
              builder: (context, snapshot) {
                final requesterName = snapshot.data ?? '...';
                final dateString = timestamp != null
                    ? intl.DateFormat.yMd('ar').add_jm().format(timestamp)
                    : '';
                return Text(
                  'أضيفت بواسطة: $requesterName\n$dateString',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  String _getLocalizedMatchType(String matchType) {
    switch (matchType) {
      case 'solo':
        return 'واحد ضد واحد';
      case 'duo':
        return 'اثنين ضد اثنين';
      case 'twovone':
      case 'twoVsOne':
        return 'اثنين ضد واحد';
      case 'threevone':
      case 'threeVsOne':
        return 'ثلاثة ضد واحد';
      default:
        return 'مباراة';
    }
  }

  Widget _buildTeamInfo(List<String> names,
      {String? customName, Color? color, bool isRightAligned = false}) {
    final hasCustomName = customName != null && customName.isNotEmpty;
    final effectiveColor =
        color ?? (hasCustomName ? Colors.amber : Colors.white);

    return Column(
      crossAxisAlignment:
          isRightAligned ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        if (hasCustomName)
          Text(
            customName,
            style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: effectiveColor),
            textAlign: isRightAligned ? TextAlign.end : TextAlign.start,
          ),
        ...names
            .map((name) => Padding(
                  padding: const EdgeInsets.only(top: 4.0),
                  child: Text(
                    name,
                    style: TextStyle(
                        fontSize: 16,
                        color: hasCustomName ? Colors.white70 : Colors.white),
                    textAlign: isRightAligned ? TextAlign.end : TextAlign.start,
                  ),
                ))
            .toList(),
      ],
    );
  }
}

// يمكنك إضافة هذا الـ Widget في ملف منفصل أو في نهاية ملف match_details_screen.dart

class CountdownTimerWidget extends StatefulWidget {
  final Timestamp creationTimestamp;
  const CountdownTimerWidget({super.key, required this.creationTimestamp});

  @override
  State<CountdownTimerWidget> createState() => _CountdownTimerWidgetState();
}

class _CountdownTimerWidgetState extends State<CountdownTimerWidget> {
  late final Timer _timer;
  Duration _timeRemaining = Duration.zero;

  @override
  void initState() {
    super.initState();
    final deadline =
        widget.creationTimestamp.toDate().add(const Duration(days: 3));
    _timeRemaining = deadline.difference(DateTime.now());

    if (!_timeRemaining.isNegative) {
      _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        setState(() {
          _timeRemaining = deadline.difference(DateTime.now());
          if (_timeRemaining.isNegative) {
            _timer.cancel();
          }
        });
      });
    }
  }

  @override
  void dispose() {
    if (_timer.isActive) {
      _timer.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_timeRemaining.isNegative) {
      return const Text(
        'انتهت المهلة، سيتم التأكيد تلقائياً.',
        style: TextStyle(color: Colors.amber),
        textAlign: TextAlign.center,
      );
    }

    final days = _timeRemaining.inDays;
    final hours = _timeRemaining.inHours % 24;
    final minutes = _timeRemaining.inMinutes % 60;
    final seconds = _timeRemaining.inSeconds % 60;

    return Text(
      'المهلة المتبقية للموافقة: ${days} يوم, ${hours} ساعة, ${minutes} د, ${seconds} ث',
      style: const TextStyle(color: Colors.amber, fontSize: 12),
      textAlign: TextAlign.center,
    );
  }
}
