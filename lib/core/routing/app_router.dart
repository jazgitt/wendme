import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/screens/otp_verification_screen.dart';
import '../../features/auth/presentation/screens/role_select_screen.dart';
import '../../features/auth/presentation/screens/sign_in_screen.dart';
import '../../features/auth/presentation/screens/splash_screen.dart';
import '../../features/home/presentation/screens/coming_soon_screen.dart';
import '../../features/home/presentation/screens/home_screen.dart';

class AppRoutes {
  AppRoutes._();

  static const splash = '/splash';
  static const signIn = '/sign-in';
  static const verify = '/verify';
  static const roleSelect = '/role';
  static const home = '/home';
  static const comingSoon = '/coming-soon';
}

final appRouter = GoRouter(
  initialLocation: AppRoutes.splash,
  routes: [
    GoRoute(
      path: AppRoutes.splash,
      builder: (context, state) => const SplashScreen(),
    ),
    GoRoute(
      path: AppRoutes.signIn,
      builder: (context, state) => const SignInScreen(),
    ),
    GoRoute(
      path: AppRoutes.verify,
      builder: (context, state) => const OtpVerificationScreen(),
    ),
    GoRoute(
      path: AppRoutes.roleSelect,
      builder: (context, state) => const RoleSelectScreen(),
    ),
    GoRoute(
      path: AppRoutes.home,
      builder: (context, state) => const HomeScreen(),
    ),
    GoRoute(
      path: AppRoutes.comingSoon,
      builder: (context, state) => ComingSoonScreen(
        title: state.uri.queryParameters['title'] ?? 'Coming soon',
      ),
    ),
  ],
);
