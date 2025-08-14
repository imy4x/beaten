import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'friend_profile_screen.dart';
import 'friend_requests_screen.dart';

class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  final _friendIdController = TextEditingController();
  bool _isSendingRequest = false;
  final _firestore = FirebaseFirestore.instance;
  final _auth = FirebaseAuth.instance;
  String? _myDisplayName;
  String? _myUserId;

  @override
  void initState() {
    super.initState();
    _fetchMyData();
  }
  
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

  Future<void> _fetchMyData() async {
    final user = _auth.currentUser;
    if (user != null) {
      final doc = await _firestore.collection('users').doc(user.uid).get();
      if (mounted && doc.exists) {
        setState(() {
          _myDisplayName = doc.data()?['displayName'];
          _myUserId = doc.data()?['user_id'];
        });
      }
    }
  }

  Future<void> _sendFriendRequest() async {
    final friendId = _friendIdController.text.trim();
    if (friendId.isEmpty) return;

    FocusScope.of(context).unfocus();
    setState(() => _isSendingRequest = true);

    try {
      final currentUser = _auth.currentUser;
      if (currentUser == null || _myDisplayName == null) {
        throw Exception("لا يمكن إرسال الطلب، بياناتك غير مكتملة.");
      }

      if (friendId == _myUserId) {
        throw Exception('لا يمكنك إضافة نفسك كصديق');
      }

      final friendQuery = await _firestore.collection('users').where('user_id', isEqualTo: friendId).limit(1).get();
      if (friendQuery.docs.isEmpty) {
        throw Exception('لم يتم العثور على لاعب بهذا الـ ID');
      }

      final friendDoc = friendQuery.docs.first;
      final friendUid = friendDoc.id;
      final friendDisplayName = friendDoc.data()['displayName'];

      final myDoc = await _firestore.collection('users').doc(currentUser.uid).get();
      final myFriends = myDoc.data()?['friends'] ?? [];
      if (myFriends.contains(friendUid)) {
        throw Exception('"$friendDisplayName" هو صديقك بالفعل!');
      }

      final existingRequestQuery = await _firestore
          .collection('friend_requests')
          .where('fromUid', isEqualTo: currentUser.uid)
          .where('toUid', isEqualTo: friendUid)
          .limit(1)
          .get();
      
      final existingRequestQuery2 = await _firestore
          .collection('friend_requests')
          .where('fromUid', isEqualTo: friendUid)
          .where('toUid', isEqualTo: currentUser.uid)
          .limit(1)
          .get();

      if (existingRequestQuery.docs.isNotEmpty || existingRequestQuery2.docs.isNotEmpty) {
        throw Exception('يوجد طلب صداقة معلق بالفعل مع هذا المستخدم.');
      }

      await _firestore.collection('friend_requests').add({
        'fromUid': currentUser.uid,
        'fromName': _myDisplayName,
        'toUid': friendUid,
        'status': 'pending',
        'timestamp': FieldValue.serverTimestamp(),
      });

      _friendIdController.clear();
      if (mounted) {
        // [تعديل] استبدال SnackBar بـ Dialog
        _showInfoDialog('تم الإرسال', 'تم إرسال طلب الصداقة إلى "$friendDisplayName" بنجاح');
      }
    } catch (e) {
      if (mounted) {
        // [تعديل] استبدال SnackBar بـ Dialog
        _showInfoDialog('خطأ', e.toString().replaceAll("Exception: ", ""), isError: true);
      }
    } finally {
      if (mounted) setState(() => _isSendingRequest = false);
    }
  }

  Future<void> _removeFriend(String friendUid) async {
    final currentUserUid = _auth.currentUser!.uid;
    try {
      final batch = _firestore.batch();
      
      final myRef = _firestore.collection('users').doc(currentUserUid);
      batch.update(myRef, {'friends': FieldValue.arrayRemove([friendUid])});

      final friendRef = _firestore.collection('users').doc(friendUid);
      batch.update(friendRef, {'friends': FieldValue.arrayRemove([currentUserUid])});
      
      await batch.commit();

      if (mounted) {
        // [تعديل] استبدال SnackBar بـ Dialog
        _showInfoDialog('تم الحذف', 'تم حذف الصديق بنجاح');
      }
    } catch (e) {
      if (mounted) {
        // [تعديل] استبدال SnackBar بـ Dialog
        _showInfoDialog('خطأ', 'حدث خطأ أثناء حذف الصديق: $e', isError: true);
      }
    }
  }

  void _showRemoveFriendDialog(String friendUid, String friendName) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تأكيد الحذف'),
        content: Text('هل أنت متأكد من رغبتك في حذف "$friendName" من قائمة أصدقائك؟ هذا سيقوم بحذفك من قائمته أيضاً.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              _removeFriend(friendUid);
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
  }

  void _logout() async {
    await FirebaseAuth.instance.signOut();
  }

  @override
  Widget build(BuildContext context) {
    final currentUserUid = _auth.currentUser?.uid;
    return Scaffold(
      appBar: AppBar(
        title: const Text('الأصدقاء'),
        actions: [
          _buildFriendRequestsButton(),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'تسجيل الخروج',
            onPressed: _logout,
          )
        ],
      ),
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: ListView(
          padding: const EdgeInsets.all(16.0),
          children: [
            _buildMyIdSection(),
            const SizedBox(height: 24),
            _buildAddFriendSection(),
            const SizedBox(height: 24),
            const Divider(),
            if (currentUserUid != null) ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8.0),
                child: Text('قائمة أصدقائك', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
              ),
              const SizedBox(height: 8),
              _buildFriendsList(currentUserUid),
            ]
          ],
        ),
      ),
    );
  }

  Widget _buildFriendRequestsButton() {
    final currentUserUid = _auth.currentUser?.uid;
    if (currentUserUid == null) return const SizedBox.shrink();

    return StreamBuilder<QuerySnapshot>(
      stream: _firestore
          .collection('friend_requests')
          .where('toUid', isEqualTo: currentUserUid)
          .where('status', isEqualTo: 'pending')
          .snapshots(),
      builder: (context, snapshot) {
        final count = snapshot.data?.docs.length ?? 0;
        return IconButton(
          icon: Badge(
            label: Text('$count'),
            isLabelVisible: count > 0,
            child: const Icon(Icons.notifications),
          ),
          onPressed: () {
            Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => const FriendRequestsScreen(),
            ));
          },
          tooltip: 'طلبات الصداقة',
        );
      },
    );
  }
  
  Widget _buildAddFriendSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _friendIdController,
          decoration: const InputDecoration(labelText: 'أدخل ID الصديق لإرسال طلب', prefixIcon: Icon(Icons.search_rounded)),
        ),
        const SizedBox(height: 12),
        _isSendingRequest
            ? const Center(child: Padding(padding: EdgeInsets.all(8.0), child: CircularProgressIndicator()))
            : ElevatedButton.icon(
                onPressed: _sendFriendRequest,
                icon: const Icon(Icons.person_add_alt_1_rounded),
                label: const Text('إرسال طلب صداقة'),
                style: ElevatedButton.styleFrom(minimumSize: const Size(double.infinity, 50)),
              ),
      ],
    );
  }

  Widget _buildMyIdSection() {
    final user = _auth.currentUser;
    if (user == null) return const Card(child: Text('المستخدم غير مسجل'));

    return StreamBuilder<DocumentSnapshot>(
      stream: _firestore.collection('users').doc(user.uid).snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting && _myUserId == null) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return const Center(child: Text('خطأ في تحميل البيانات'));
        }
        if (!snapshot.hasData || !snapshot.data!.exists) {
          return const Center(child: Text('تعذر تحميل الـ ID'));
        }

        final myData = snapshot.data!.data() as Map<String, dynamic>;
        final myId = myData['user_id'] as String?;
        
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _myDisplayName == null) {
             setState(() {
               _myDisplayName = myData['displayName'];
               _myUserId = myData['user_id'];
             });
          }
        });

        if (myId == null) return const Center(child: Text('تعذر تحميل الـ ID'));

        return Card(
          elevation: 6,
          shadowColor: Theme.of(context).colorScheme.primary.withOpacity(0.3),
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              children: [
                Text('الـ ID الخاص بك للمشاركة', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 12),
                GestureDetector(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: myId));
                    // [تعديل] استبدال SnackBar بـ Dialog
                    _showInfoDialog('تم النسخ', 'تم نسخ الـ ID بنجاح!');
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Theme.of(context).colorScheme.primary)
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(myId, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold, letterSpacing: 4)),
                        const SizedBox(width: 16),
                        Icon(Icons.copy_all_rounded, color: Theme.of(context).colorScheme.secondary),
                      ],
                    )
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildFriendsList(String currentUserUid) {
    return StreamBuilder<DocumentSnapshot>(
      stream: _firestore.collection('users').doc(currentUserUid).snapshots(),
      builder: (context, userSnapshot) {
        if (!userSnapshot.hasData) return const Center(child: CircularProgressIndicator());

        final userData = userSnapshot.data!.data() as Map<String, dynamic>?;
        final List<dynamic> friendUids = userData?['friends'] ?? [];

        if (friendUids.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 20.0),
              child: Column(
                children: [
                  Icon(Icons.people_outline_rounded, size: 60, color: Colors.grey[700]),
                  const SizedBox(height: 16),
                  const Text('ليس لديك أصدقاء بعد', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  const Text('أرسل طلبات صداقة باستخدام الـ ID الخاص بهم', style: TextStyle(color: Colors.grey), textAlign: TextAlign.center),
                ],
              ),
            )
          );
        }

        return FutureBuilder<QuerySnapshot>(
          future: friendUids.isNotEmpty 
                  ? _firestore.collection('users').where(FieldPath.documentId, whereIn: friendUids).get()
                  : Future.value(null),
          builder: (context, friendsSnapshot) {
            if (friendsSnapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
            if (friendsSnapshot.hasError || !friendsSnapshot.hasData || friendsSnapshot.data!.docs.isEmpty) return const Center(child: Text('خطأ في جلب بيانات الأصدقاء.'));

            final friendsDocs = friendsSnapshot.data!.docs;

            return ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: friendsDocs.length,
              separatorBuilder: (context, index) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final friendDoc = friendsDocs[index];
                final friendData = friendDoc.data() as Map<String, dynamic>;
                final displayName = friendData['displayName'] ?? friendData['username'] ?? 'اسم غير معروف';
                
                return Card(
                  child: ListTile(
                    onTap: () {
                      Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => FriendProfileScreen(
                          friendUid: friendDoc.id,
                          friendDisplayName: displayName,
                        ),
                      ));
                    },
                    leading: CircleAvatar(
                      backgroundColor: Theme.of(context).colorScheme.secondary,
                      child: Text(displayName.isNotEmpty ? displayName[0].toUpperCase() : '?', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.black)),
                    ),
                    title: Text(displayName, style: const TextStyle(fontWeight: FontWeight.bold)),
                    trailing: IconButton(
                      icon: Icon(Icons.person_remove_outlined, color: Colors.red.shade300),
                      onPressed: () => _showRemoveFriendDialog(friendDoc.id, displayName),
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }
}
