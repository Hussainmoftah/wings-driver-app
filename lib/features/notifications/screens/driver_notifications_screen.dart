import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../models/driver_notification_model.dart';
import '../services/driver_notification_service.dart';
import 'package:sadeem_ui/sadeem_ui.dart';

class DriverNotificationsScreen extends StatefulWidget {
  const DriverNotificationsScreen({super.key});

  @override
  State<DriverNotificationsScreen> createState() =>
      _DriverNotificationsScreenState();
}

class _DriverNotificationsScreenState extends State<DriverNotificationsScreen> {
  final DriverNotificationService _notificationService =
      DriverNotificationService();
  final ScrollController _scrollController = ScrollController();
  List<DriverNotificationItem> _notifications = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _loadFailed = false;
  bool _hasMore = false;
  int _page = 1;
  int _unreadCount = 0;
  String _selectedCategory = 'all';

  /// يزيد مع كل تحميل من الأول، فيُهمل رد طلب قديم وصل بعد تغيير الفلتر
  int _loadGeneration = 0;

  final List<Map<String, String>> _categories = [
    {'id': 'all', 'title': 'الكل 🔔'},
    {'id': 'order', 'title': 'مهام التوصيل 🛵'},
    {'id': 'financial', 'title': 'الأرباح والمالية 💰'},
    {'id': 'operational', 'title': 'تنبيهات النظام ℹ️'},
  ];

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _loadNotifications();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 300) {
      _loadMore();
    }
  }

  /// تحميل الصفحة الأولى للفلتر الحالي (عند الفتح وتغيير الفلتر والسحب للتحديث)
  Future<void> _loadNotifications() async {
    final generation = ++_loadGeneration;
    setState(() {
      _isLoading = _notifications.isEmpty || _loadFailed;
      _loadFailed = false;
      _isLoadingMore = false;
    });
    final page = await _notificationService.getNotifications(
      category: _selectedCategory,
    );
    if (!mounted || generation != _loadGeneration) return;
    setState(() {
      _isLoading = false;
      if (page == null) {
        _loadFailed = _notifications.isEmpty;
        return;
      }
      _notifications = page.items;
      _page = page.currentPage;
      _hasMore = page.hasMore;
      _unreadCount = page.unreadCount;
    });
  }

  Future<void> _loadMore() async {
    if (_isLoading || _isLoadingMore || !_hasMore) return;
    final generation = _loadGeneration;
    setState(() => _isLoadingMore = true);
    final page = await _notificationService.getNotifications(
      page: _page + 1,
      category: _selectedCategory,
    );
    if (!mounted || generation != _loadGeneration) return;
    setState(() {
      _isLoadingMore = false;
      if (page == null) return; // يحاول مرة أخرى مع التمرير التالي
      // إشعار جديد يصل أثناء التصفح يزيح الصفحات، فلا نكرر ما عندنا
      final known = _notifications.map((n) => n.id).toSet();
      _notifications = [
        ..._notifications,
        ...page.items.where((n) => !known.contains(n.id)),
      ];
      _page = page.currentPage;
      _hasMore = page.hasMore;
      _unreadCount = page.unreadCount;
    });
  }

  void _selectCategory(String category) {
    if (category == _selectedCategory) return;
    setState(() {
      _selectedCategory = category;
      _notifications = [];
      _hasMore = false;
    });
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
    _loadNotifications();
  }

  Future<void> _markAllAsRead() async {
    final success = await _notificationService.markAllAsRead();
    if (success && mounted) {
      setState(() {
        _notifications = _notifications
            .map((n) => n.copyWith(isRead: true))
            .toList();
        _unreadCount = 0;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'تم تعليم جميع الإشعارات كمقروءة',
            style: TextStyle(fontFamily: 'Tajawal'),
          ),
          backgroundColor: AppColors.onlineGreen,
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _onNotificationTap(DriverNotificationItem item) async {
    if (!item.isRead) {
      final marked = await _notificationService.markAsRead(item.id);
      if (marked && mounted) {
        setState(() {
          final index = _notifications.indexWhere((n) => n.id == item.id);
          if (index != -1) {
            _notifications[index] = _notifications[index].copyWith(
              isRead: true,
            );
          }
          if (_unreadCount > 0) _unreadCount--;
        });
      }
    }

    if (!mounted) return;

    // Handle action routing
    if (item.actionType == 'open_order' || item.category == 'order') {
      Navigator.pop(context, true); // return to home to refresh order
    } else {
      _showNotificationDetailsModal(item);
    }
  }

  void _showNotificationDetailsModal(DriverNotificationItem item) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: context.sc.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _getCategoryColor(
                      item.category,
                    ).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    _getCategoryIcon(item.category),
                    color: _getCategoryColor(item.category),
                    size: 24,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          fontFamily: 'Tajawal',
                          color: context.sc.textPrimary,
                        ),
                      ),
                      if (item.createdAt != null)
                        Text(
                          _formatDate(item.createdAt!),
                          style: TextStyle(
                            fontSize: 12,
                            color: context.sc.textSecondary,
                            fontFamily: 'Tajawal',
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Divider(color: context.sc.borderSubtle),
            const SizedBox(height: 12),
            Text(
              item.body,
              style: TextStyle(
                fontSize: 14,
                height: 1.6,
                fontFamily: 'Tajawal',
                color: context.sc.textPrimary,
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: () => Navigator.pop(ctx),
                child: const Text(
                  'إغلاق',
                  style: TextStyle(
                    fontFamily: 'Tajawal',
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Color _getCategoryColor(String category) {
    switch (category) {
      case 'order':
        return AppColors.primary;
      case 'financial':
        return AppColors.onlineGreen;
      case 'operational':
        return AppColors.busyOrange;
      default:
        return AppColors.purple;
    }
  }

  IconData _getCategoryIcon(String category) {
    switch (category) {
      case 'order':
        return Icons.delivery_dining_rounded;
      case 'financial':
        return Icons.account_balance_wallet_rounded;
      case 'operational':
        return Icons.campaign_rounded;
      default:
        return Icons.notifications_active_rounded;
    }
  }

  String _formatDate(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 1) return 'الآن';
    if (diff.inMinutes < 60) return 'منذ ${diff.inMinutes} دقيقة';
    if (diff.inHours < 24) return 'منذ ${diff.inHours} ساعة';
    return '${dt.day}/${dt.month}/${dt.year}';
  }

  @override
  Widget build(BuildContext context) {
    final unreadCount = _unreadCount;

    return Scaffold(
      backgroundColor: context.sc.surfaceMuted,
      appBar: AppBar(
        backgroundColor: AppColors.darkCard,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: Colors.white,
            size: 20,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          children: [
            const Text(
              'مركز الإشعارات',
              style: TextStyle(
                fontFamily: 'Tajawal',
                fontWeight: FontWeight.bold,
                fontSize: 18,
                color: Colors.white,
              ),
            ),
            if (unreadCount > 0) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.offlineRed,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$unreadCount جديد',
                  style: const TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          if (unreadCount > 0)
            TextButton.icon(
              onPressed: _markAllAsRead,
              icon: const Icon(
                Icons.done_all_rounded,
                color: AppColors.onlineGreen,
                size: 18,
              ),
              label: const Text(
                'قراءة الكل',
                style: TextStyle(
                  fontFamily: 'Tajawal',
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          // Filter categories
          Container(
            color: AppColors.darkCard,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _categories.map((cat) {
                  final isSelected = _selectedCategory == cat['id'];
                  return Padding(
                    padding: const EdgeInsets.only(left: 8.0),
                    child: ChoiceChip(
                      label: Text(
                        cat['title']!,
                        style: TextStyle(
                          fontFamily: 'Tajawal',
                          fontSize: 12,
                          fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.normal,
                          color: isSelected
                              ? Colors.white
                              : context.sc.textSecondary,
                        ),
                      ),
                      selected: isSelected,
                      selectedColor: AppColors.primary,
                      backgroundColor: AppColors.darkCardSecondary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      onSelected: (selected) {
                        if (selected) _selectCategory(cat['id']!);
                      },
                    ),
                  );
                }).toList(),
              ),
            ),
          ),

          // Content List
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(color: AppColors.primary),
                  )
                : RefreshIndicator(
                    onRefresh: _loadNotifications,
                    color: AppColors.primary,
                    child: _notifications.isEmpty
                        // قابل للسحب حتى وهو فاضي، عشان السحب للتحديث يشتغل
                        ? LayoutBuilder(
                            builder: (ctx, constraints) =>
                                SingleChildScrollView(
                                  physics:
                                      const AlwaysScrollableScrollPhysics(),
                                  child: SizedBox(
                                    height: constraints.maxHeight,
                                    child: _loadFailed
                                        ? _buildErrorState()
                                        : _buildEmptyState(),
                                  ),
                                ),
                          )
                        : ListView.separated(
                            controller: _scrollController,
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.all(16),
                            itemCount:
                                _notifications.length + (_hasMore ? 1 : 0),
                            separatorBuilder: (ctx, i) =>
                                const SizedBox(height: 10),
                            itemBuilder: (ctx, i) {
                              if (i >= _notifications.length) {
                                return const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 12),
                                  child: Center(
                                    child: SizedBox(
                                      width: 24,
                                      height: 24,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.5,
                                        color: AppColors.primary,
                                      ),
                                    ),
                                  ),
                                );
                              }
                              final item = _notifications[i];
                              return _buildNotificationCard(item);
                            },
                          ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildNotificationCard(DriverNotificationItem item) {
    final color = _getCategoryColor(item.category);
    final icon = _getCategoryIcon(item.category);

    return InkWell(
      onTap: () => _onNotificationTap(item),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: item.isRead ? context.sc.surface : context.sc.surfaceMuted,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: item.isRead
                ? context.sc.borderSubtle
                : color.withValues(alpha: 0.35),
            width: item.isRead ? 1 : 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: item.isRead ? 0.02 : 0.05),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          item.title,
                          style: TextStyle(
                            fontFamily: 'Tajawal',
                            fontWeight: item.isRead
                                ? FontWeight.w600
                                : FontWeight.bold,
                            fontSize: 14,
                            color: context.sc.textPrimary,
                          ),
                        ),
                      ),
                      if (!item.isRead)
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: AppColors.primary,
                            shape: BoxShape.circle,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.body,
                    style: TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 12,
                      color: item.isRead
                          ? context.sc.textSecondary
                          : context.sc.textStrong,
                      height: 1.4,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 8),
                  if (item.createdAt != null)
                    Text(
                      _formatDate(item.createdAt!),
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 12,
                        color: context.sc.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.wifi_off_rounded,
            size: 48,
            color: context.sc.textDisabled,
          ),
          const SizedBox(height: 16),
          Text(
            'تعذّر تحميل الإشعارات',
            style: TextStyle(
              fontFamily: 'Tajawal',
              fontWeight: FontWeight.bold,
              fontSize: 16,
              color: context.sc.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'تأكد من الاتصال بالإنترنت وحاول مرة أخرى.',
            style: TextStyle(
              fontFamily: 'Tajawal',
              fontSize: 12,
              color: context.sc.textSecondary,
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _loadNotifications,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text(
              'إعادة المحاولة',
              style: TextStyle(fontFamily: 'Tajawal'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: context.sc.surface,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 10,
                ),
              ],
            ),
            child: Icon(
              Icons.notifications_off_outlined,
              size: 48,
              color: context.sc.textDisabled,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'لا توجد إشعارات حالياً',
            style: TextStyle(
              fontFamily: 'Tajawal',
              fontWeight: FontWeight.bold,
              fontSize: 16,
              color: context.sc.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'ستظهر هنا إشعارات مهام التوصيل، التحديثات المالية، وتنبيهات الإدارة فور صدورها.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Tajawal',
              fontSize: 12,
              color: context.sc.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
