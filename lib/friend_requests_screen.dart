import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class FriendRequestsScreen extends StatefulWidget {
  const FriendRequestsScreen({super.key});

  @override
  State<FriendRequestsScreen> createState() => _FriendRequestsScreenState();
}

class _FriendRequestsScreenState extends State<FriendRequestsScreen> {
  final _firestore = FirebaseFirestore.instance;
  final _auth = FirebaseAuth.instance;

  // [جديد] دالة لعرض نافذة منبثقة بالرسائل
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

  Future<void> _handleRequest(String docId, String fromUid, String action) async {
    final currentUserUid = _auth.currentUser!.uid;

    try {
      if (action == 'accept') {
        final batch = _firestore.batch();

        final currentUserRef = _firestore.collection('users').doc(currentUserUid);
        batch.update(currentUserRef, {'friends': FieldValue.arrayUnion([fromUid])});

        final otherUserRef = _firestore.collection('users').doc(fromUid);
        batch.update(otherUserRef, {'friends': FieldValue.arrayUnion([currentUserUid])});
        
        batch.delete(_firestore.collection('friend_requests').doc(docId));
        
        await batch.commit();
        
        // [تعديل] استبدال SnackBar بـ Dialog
        _showInfoDialog('تم بنجاح', 'تم قبول الصداقة بنجاح!');
        
      } else { // في حالة الرفض
        await _firestore.collection('friend_requests').doc(docId).delete();
        // [تعديل] استبدال SnackBar بـ Dialog
        _showInfoDialog('تم الرفض', 'تم رفض طلب الصداقة.');
      }
    } catch (e) {
      // [تعديل] استبدال SnackBar بـ Dialog
      _showInfoDialog('حدث خطأ', e.toString(), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUserUid = _auth.currentUser!.uid;

    return Scaffold(
      appBar: AppBar(
        title: const Text('طلبات الصداقة'),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: _firestore
            .collection('friend_requests')
            .where('toUid', isEqualTo: currentUserUid)
            .where('status', isEqualTo: 'pending')
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return const Center(
              child: Text('لا توجد طلبات صداقة حالياً.'),
            );
          }

          final requests = snapshot.data!.docs;

          return ListView.builder(
            itemCount: requests.length,
            itemBuilder: (context, index) {
              final request = requests[index];
              final fromName = request['fromName'] ?? 'مستخدم غير معروف';

              return Card(
                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: ListTile(
                  leading: CircleAvatar(
                    child: Text(fromName.isNotEmpty ? fromName[0] : '?'),
                  ),
                  title: Text(fromName),
                  subtitle: const Text('أرسل إليك طلب صداقة'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.check_circle, color: Colors.green),
                        onPressed: () => _handleRequest(request.id, request['fromUid'], 'accept'),
                        tooltip: 'قبول',
                      ),
                      IconButton(
                        icon: const Icon(Icons.cancel, color: Colors.red),
                        onPressed: () => _handleRequest(request.id, request['fromUid'], 'decline'),
                        tooltip: 'رفض',
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
