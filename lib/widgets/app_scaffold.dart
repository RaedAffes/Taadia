import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:ta3dia/l10n/app_localizations.dart';
import 'package:ta3dia/services/auth_services.dart';
import 'package:ta3dia/screens/register_screen.dart';
import 'package:ta3dia/screens/settings_screen.dart';
import 'package:ta3dia/screens/admin_manage_users.dart';
import 'package:ta3dia/screens/user_dashboard.dart';
import 'package:ta3dia/widgets/taadia_background.dart';
import 'package:ta3dia/widgets/islamic_header.dart';
import 'package:ta3dia/services/feedback_service.dart';
import 'package:ta3dia/screens/admin_feedback_screen.dart';
import 'package:ta3dia/screens/user_feedback_screen.dart';
import 'package:ta3dia/screens/private_taadias_list_screen.dart';
import 'package:ta3dia/screens/home_screen.dart';
import 'package:ta3dia/screens/admin_manage_taadia_screen.dart';
import 'package:ta3dia/screens/manage_groups_screen.dart';
import 'package:ta3dia/widgets/offline_banner.dart';

class AppScaffold extends StatefulWidget {
  final Widget body;
  final String? title;
  final String? subtitle;
  final List<Widget>? actions;
  final Widget? floatingActionButton;

  const AppScaffold({
    super.key,
    required this.body,
    this.title,
    this.subtitle,
    this.actions,
    this.floatingActionButton,
  });

  @override
  State<AppScaffold> createState() => _AppScaffoldState();
}

class _AuthFlags {
  final bool isGuest;
  final bool isAdmin;

  const _AuthFlags({required this.isGuest, required this.isAdmin});

  static _AuthFlags of(AuthService auth) => _AuthFlags(
    isGuest: auth.appUser?.authProvider == 'anonymous',
    isAdmin: auth.isAdmin,
  );

  @override
  bool operator ==(Object other) =>
      other is _AuthFlags &&
      other.isGuest == isGuest &&
      other.isAdmin == isAdmin;

  @override
  int get hashCode => Object.hash(isGuest, isAdmin);
}

class _AppScaffoldState extends State<AppScaffold> {
  /// The header paints [_kHeaderMaxHeight] tall when the page is at rest and
  /// [_kHeaderMinHeight] tall once it is fully compacted.
  static const double _kHeaderMaxHeight = 200.0;
  static const double _kHeaderMinHeight = 64.0;

  /// Vertical scroll travel over which the header goes from fully expanded to
  /// fully compacted. This has to stay in sync with the two heights above.
  ///
  /// The incoming scroll offset is *normalised* against it rather than clamped
  /// to it: a page that is only a little taller than the viewport has a
  /// [ScrollMetrics.maxScrollExtent] well under this distance, so clamping the
  /// raw offset pinned the header at an intermediate height with no further
  /// scroll left to finish the job. Scaling by the available travel makes the
  /// header reach [_kHeaderMinHeight] exactly at the end of the page, whatever
  /// its length.
  static const double _kCollapseDistance =
      _kHeaderMaxHeight - _kHeaderMinHeight;

  /// The app bar box is re-laid-out on every height change, and the body slot
  /// is resized with it. Quantizing the travel keeps a fast fling from
  /// queueing more layouts in a single frame than the frame can retire.
  static const double _kLayoutQuantum = 2.0;

  /// How far the header has compacted, 0..[_kCollapseDistance]. Pinned at
  /// [_kCollapseDistance] once compacted so that scrolling past the point of
  /// full compaction costs nothing.
  final _collapseNotifier = ValueNotifier<double>(0);

  /// The drawer does not depend on the scroll offset, but it sits inside
  /// [Scaffold] and would otherwise be rebuilt on every quantized step.
  Widget? _drawer;
  (bool, bool, ColorScheme, AppLocalizations)? _drawerCacheKey;

  @override
  void dispose() {
    _collapseNotifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final authFlags = context.select<AuthService, _AuthFlags>(_AuthFlags.of);
    final isGuest = authFlags.isGuest;
    final isAdmin = authFlags.isAdmin;
    final cs = Theme.of(context).colorScheme;

    // Built here, once per build of this State, and handed to the Scaffold
    // below as a single instance. It used to be constructed inside the
    // [ValueListenableBuilder], which meant every quantized 2px step of the
    // header produced brand new widget instances for the whole body column --
    // the evaluation page's Form, its range criterion cards, the 420px question
    // pager -- so the entire subtree was rebuilt on every step of a slow drag.
    // The Scaffold still re-lays the body out as the app bar slot resizes, but
    // nothing in it rebuilds.
    final bodyColumn = Column(
      children: [
        OfflineBanner(),
        Expanded(
          child: NotificationListener<ScrollNotification>(
            onNotification: _onBodyScrollNotification,
            child: TaadiaBackground(child: widget.body),
          ),
        ),
      ],
    );

    // Has to sit above the Scaffold: the app bar height is sampled by
    // Scaffold.build(), so the notifier has to drive a Scaffold rebuild rather
    // than just its own subtree.
    return ValueListenableBuilder<double>(
      valueListenable: _collapseNotifier,
      builder: (context, collapse, _) {
        final progress = Curves.easeOutCubic.transform(
          (collapse / _kCollapseDistance).clamp(0.0, 1.0),
        );
        final headerHeight = _kHeaderMaxHeight - progress * _kCollapseDistance;

        return Scaffold(
          // Resizing the slot along with the painting is what keeps the body
          // flush against the header. With a fixed slot the compacted header
          // left [_kCollapseDistance] of dead space, the page appeared to
          // "collapse" at the bottom, and the content could be scrolled past
          // its own end.
          appBar: PreferredSize(
            preferredSize: Size.fromHeight(headerHeight),
            // The header's height changes on every 2px step of a scroll, so its
            // layer is re-rastered on every one of those steps. Wrapping it in
            // its own RepaintBoundary keeps that re-raster confined to the
            // header instead of invalidating the body's layer too, and keeps the
            // 35 animated header dots from dirtying the form behind them.
            child: RepaintBoundary(
              child: IslamicHeader(
                title: widget.title ?? '',
                subtitle: widget.subtitle,
                height: headerHeight,
                leading: Builder(
                  builder: (ctx) {
                    final isFirst = ModalRoute.of(ctx)?.isFirst ?? true;
                    return IconButton(
                      icon: Icon(
                        isFirst ? Icons.menu : Icons.arrow_back,
                        color: Colors.white,
                      ),
                      tooltip: isFirst ? null : l.goBack,
                      onPressed: () {
                        if (isFirst) {
                          Scaffold.of(ctx).openEndDrawer();
                        } else {
                          Navigator.of(ctx).pop();
                        }
                      },
                    );
                  },
                ),
                actions: widget.actions,
              ),
            ),
          ),
          endDrawer: _buildDrawer(
            context,
            l: l,
            cs: cs,
            isGuest: isGuest,
            isAdmin: isAdmin,
          ),
          body: bodyColumn,
          floatingActionButton: widget.floatingActionButton,
        );
      },
    );
  }

  bool _onBodyScrollNotification(ScrollNotification notification) {
    // depth == 0 is the body's own scroll view. Nested scrollables -- the
    // question pager's horizontal PageView, the scrollable question text boxes
    // -- bubble with a greater depth and used to drag the header around while
    // the user was swiping between questions.
    if (notification.depth != 0 || notification.metrics.axis != Axis.vertical) {
      return false;
    }
    if (notification is! ScrollUpdateNotification &&
        notification is! ScrollEndNotification) {
      return false;
    }
    final metrics = notification.metrics;
    final travel = math.min(metrics.maxScrollExtent, _kCollapseDistance);
    final collapse = travel <= 0
        ? 0.0
        : (metrics.pixels / travel).clamp(0.0, 1.0) * _kCollapseDistance;
    final quantized =
        (collapse / _kLayoutQuantum).roundToDouble() * _kLayoutQuantum;
    if (quantized != _collapseNotifier.value) {
      _collapseNotifier.value = quantized;
    }
    return false;
  }

  Widget _buildDrawer(
    BuildContext context, {
    required AppLocalizations l,
    required ColorScheme cs,
    required bool isGuest,
    required bool isAdmin,
  }) {
    final key = (isGuest, isAdmin, cs, l);
    if (_drawer != null && _drawerCacheKey == key) return _drawer!;
    final drawer = _buildDrawerUncached(
      context,
      l: l,
      cs: cs,
      isGuest: isGuest,
      isAdmin: isAdmin,
    );
    _drawer = drawer;
    _drawerCacheKey = key;
    return drawer;
  }

  Widget _buildDrawerUncached(
    BuildContext context, {
    required AppLocalizations l,
    required ColorScheme cs,
    required bool isGuest,
    required bool isAdmin,
  }) {
    final auth = Provider.of<AuthService>(context, listen: false);
    return Drawer(
      child: Column(
        children: [
          DrawerHeader(
            margin: EdgeInsets.zero,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  cs.primaryContainer.withValues(alpha: 0.3),
                  cs.surface,
                ],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
            child: Center(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 24),
                child: Image.asset(
                  'assets/images/app logo.png',
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => Icon(
                    Icons.task_alt,
                    size: 64,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ),
          ListTile(
            leading: Icon(Icons.person, color: cs.onSurface),
            title: Text(l.settings, style: TextStyle(color: cs.onSurface)),
            onTap: () {
              Navigator.pop(context);
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => SettingsScreen()),
              );
            },
          ),
          if (!isAdmin)
            ListTile(
              leading: Icon(Icons.rocket_launch, color: cs.onSurface),
              title: Text(l.startTaadia, style: TextStyle(color: cs.onSurface)),
              onTap: () {
                Navigator.pop(context);
                Navigator.of(context).popUntil((route) => route.isFirst);
              },
            ),
          if (isAdmin) ...[
            ListTile(
              leading: Icon(Icons.people, color: cs.onSurface),
              title: Text(l.manageUsers, style: TextStyle(color: cs.onSurface)),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => ManageUsersScreen()),
                );
              },
            ),
            ListTile(
              leading: Icon(Icons.group_work, color: cs.onSurface),
              title: Text(
                l.manageGroups,
                style: TextStyle(color: cs.onSurface),
              ),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => ManageGroupsScreen()),
                );
              },
            ),
          ],
          if (isGuest)
            ListTile(
              leading: Icon(Icons.person_add, color: cs.onSurface),
              title: Text(l.signUp, style: TextStyle(color: cs.onSurface)),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => RegisterScreen()),
                );
              },
            ),
          if (isAdmin)
            ListTile(
              leading: Icon(Icons.feedback, color: cs.onSurface),
              title: Text(
                l.viewFeedback,
                style: TextStyle(color: cs.onSurface),
              ),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => AdminFeedbackScreen()),
                );
              },
            ),
          if (!isAdmin)
            ListTile(
              leading: Icon(Icons.feedback, color: cs.onSurface),
              title: Text(
                l.giveFeedback,
                style: TextStyle(color: cs.onSurface),
              ),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => UserFeedbackScreen()),
                );
              },
            ),
          Spacer(),
          SizedBox(height: 16),
          _logoutTile(context, auth),
          SizedBox(height: MediaQuery.of(context).padding.bottom + 45),
        ],
      ),
    );
  }

  Widget _logoutTile(BuildContext context, AuthService auth) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    return ListTile(
      leading: Icon(Icons.logout, color: cs.error),
      title: Text(l.logout, style: TextStyle(color: cs.error)),
      onTap: () {
        Navigator.pop(context);
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(l.logout),
            content: Text(l.areYouSure),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(l.cancel),
              ),
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  Navigator.of(context).popUntil((route) => route.isFirst);
                  auth.signOut();
                },
                child: Text(l.logout, style: TextStyle(color: cs.error)),
              ),
            ],
          ),
        );
      },
    );
  }
}
