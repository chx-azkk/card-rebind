import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/home/pages/home_page.dart';
import '../../features/home/pages/phone_bindings_page.dart';
import '../../features/sms/pages/sms_center_page.dart';
import '../../features/binding/pages/add_binding_page.dart';
import '../../features/binding/pages/binding_detail_page.dart';
import '../../features/platform/pages/platform_list_page.dart';
import '../../features/profile/pages/profile_page.dart';
import '../../features/profile/pages/settings_page.dart';
import '../widgets/main_scaffold.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/home',
    routes: [
      ShellRoute(
        builder: (context, state, child) {
          return MainScaffold(child: child);
        },
        routes: [
          GoRoute(
            path: '/home',
            builder: (context, state) => const HomePage(),
            routes: [
              GoRoute(
                path: 'phone/:phoneNumber',
                builder: (context, state) {
                  final phone = state.pathParameters['phoneNumber'] ?? '';
                  return PhoneBindingsPage(
                    phoneNumber: Uri.decodeComponent(phone),
                  );
                },
                routes: [
                  GoRoute(
                    path: 'binding/:id',
                    builder: (context, state) {
                      final id = state.pathParameters['id']!;
                      return BindingDetailPage(bindingId: id);
                    },
                  ),
                ],
              ),
            ],
          ),
          GoRoute(
            path: '/sms',
            builder: (context, state) => const SmsCenterPage(),
          ),
          GoRoute(
            path: '/add',
            builder: (context, state) => const AddBindingPage(),
          ),
          GoRoute(
            path: '/platforms',
            builder: (context, state) => const PlatformListPage(),
          ),
          GoRoute(
            path: '/profile',
            builder: (context, state) => const ProfilePage(),
          ),
        ],
      ),
      GoRoute(
        path: '/binding/:id',
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return BindingDetailPage(bindingId: id);
        },
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsPage(),
      ),
    ],
  );
});
