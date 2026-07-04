import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/services/supabase_service.dart';

class ConversationsListScreen extends StatefulWidget {
  const ConversationsListScreen({super.key});

  @override
  State<ConversationsListScreen> createState() => _ConversationsListScreenState();
}

class _ConversationsListScreenState extends State<ConversationsListScreen> {
  List<Map<String, dynamic>> _conversations = [];
  bool _loading = true;
  String? _currentUserId;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _currentUserId = SupabaseService.instance.client.auth.currentUser?.id;
    _loadConversations();
    // Refresh every 10 seconds
    _refreshTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      _loadConversations(silent: true);
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadConversations({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final uid = _currentUserId;
      if (uid == null) return;

      // Get all messages involving current user, grouped by conversation
      final res = await SupabaseService.instance.client
          .from('messages')
          .select()
          .or('sender_id.eq.$uid,receiver_id.eq.$uid')
          .order('created_at', ascending: false);

      // Group by conversation partner
      final Map<String, Map<String, dynamic>> convMap = {};
      for (final msg in res as List) {
        final senderId = msg['sender_id'] as String?;
        final receiverId = msg['receiver_id'] as String?;
        final partnerId = senderId == uid ? receiverId : senderId;
        if (partnerId == null) continue;

        if (!convMap.containsKey(partnerId)) {
          convMap[partnerId] = {
            'partner_id': partnerId,
            'last_message': msg['text'] ?? '',
            'last_time': msg['created_at'] ?? '',
            'partner_name': null,
            'partner_avatar': null,
          };
        }
      }

      // Fetch partner profiles
      if (convMap.isNotEmpty) {
        final partnerIds = convMap.keys.toList();
        final profiles = await SupabaseService.instance.client
            .from('profiles')
            .select('id, full_name, avatar_url')
            .inFilter('id', partnerIds);

        for (final p in profiles as List) {
          final id = p['id'] as String;
          if (convMap.containsKey(id)) {
            convMap[id]!['partner_name'] = p['full_name'] ?? 'مستخدم حرفة';
            convMap[id]!['partner_avatar'] = p['avatar_url'];
          }
        }
      }

      if (mounted) {
        setState(() {
          _conversations = convMap.values.toList();
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _formatTime(String? dateStr) {
    if (dateStr == null) return '';
    try {
      final dt = DateTime.parse(dateStr).toLocal();
      final now = DateTime.now();
      final diff = now.difference(dt);
      if (diff.inMinutes < 1) return 'الآن';
      if (diff.inHours < 1) return 'منذ ${diff.inMinutes} د';
      if (diff.inDays < 1) return 'منذ ${diff.inHours} س';
      if (diff.inDays == 1) return 'أمس';
      return '${diff.inDays} أيام';
    } catch (_) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F6FA),
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(context),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _conversations.isEmpty
                      ? _buildEmptyState()
                      : RefreshIndicator(
                          onRefresh: _loadConversations,
                          child: ListView.builder(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            itemCount: _conversations.length,
                            itemBuilder: (ctx, i) =>
                                _buildConversationTile(_conversations[i]),
                          ),
                        ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: const BoxDecoration(
        color: AppColors.backgroundWhite,
        border: Border(bottom: BorderSide(color: AppColors.border, width: 0.5)),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppColors.backgroundGrey,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.arrow_forward_ios,
                  color: AppColors.textPrimary, size: 16),
            ),
          ),
          const Spacer(),
          Text('المحادثات',
              style: AppTextStyles.headlineSmall.copyWith(fontSize: 18),
              textDirection: TextDirection.rtl),
          const Spacer(),
          const SizedBox(width: 36), // balance
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 90,
            height: 90,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.chat_bubble_outline,
                size: 44, color: AppColors.primary),
          ),
          const SizedBox(height: 20),
          Text('لا توجد محادثات بعد',
              style: AppTextStyles.headlineSmall.copyWith(fontSize: 18)),
          const SizedBox(height: 8),
          Text(
            'ابدأ بالتواصل مع حرفي\nمن صفحة ملفه الشخصي',
            style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textSecondary),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildConversationTile(Map<String, dynamic> conv) {
    final name = conv['partner_name'] ?? 'مستخدم حرفة';
    final lastMsg = conv['last_message'] ?? '';
    final time = _formatTime(conv['last_time']);
    final avatarUrl = conv['partner_avatar'] as String?;
    final partnerId = conv['partner_id'] as String;

    return GestureDetector(
      onTap: () => Navigator.pushNamed(
        context,
        '/chat',
        arguments: {
          'target_user_id': partnerId,
          'target_name': name,
        },
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.backgroundWhite,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            // Time
            Text(time,
                style: AppTextStyles.bodySmall
                    .copyWith(color: AppColors.textLight, fontSize: 11)),
            const Spacer(),
            // Name + last message
            Expanded(
              flex: 5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(name,
                      style: AppTextStyles.titleSmall
                          .copyWith(fontSize: 15, fontWeight: FontWeight.w700),
                      textDirection: TextDirection.rtl,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 4),
                  Text(
                    lastMsg.isEmpty ? 'محادثة جديدة' : lastMsg,
                    style: AppTextStyles.bodySmall
                        .copyWith(color: AppColors.textSecondary),
                    textDirection: TextDirection.rtl,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            // Avatar
            Container(
              width: 48,
              height: 48,
              decoration: const BoxDecoration(
                color: AppColors.backgroundGrey,
                shape: BoxShape.circle,
              ),
              child: ClipOval(
                child: avatarUrl != null
                    ? Image.network(
                        avatarUrl,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) =>
                            const Icon(Icons.person, color: AppColors.textLight, size: 24),
                      )
                    : _buildInitialsAvatar(name),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInitialsAvatar(String name) {
    final initials = name.isNotEmpty
        ? name.trim().split(' ').map((w) => w.isNotEmpty ? w[0] : '').take(2).join()
        : '؟';
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.primary, AppColors.primaryLight],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Center(
        child: Text(
          initials,
          style: GoogleFonts.cairo(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}
