import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/auth/presentation/screens/otp_verification_screen.dart';
import '../../features/auth/presentation/screens/role_select_screen.dart';
import '../../features/auth/presentation/screens/sign_in_screen.dart';
import '../../features/auth/presentation/screens/splash_screen.dart';
import '../../features/admin/presentation/screens/admin_screen.dart';
import '../../features/help/presentation/screens/help_faq_screen.dart';
import '../../features/help/presentation/screens/privacy_security_screen.dart';
import '../../features/home/presentation/screens/coming_soon_screen.dart';
import '../../features/home/presentation/screens/home_screen.dart';
import '../../features/notifications/presentation/screens/notifications_screen.dart';
import '../../features/profile/presentation/screens/profile_screen.dart';
import '../../features/rides/presentation/screens/connect_screen.dart';
import '../../features/rides/presentation/screens/find_ride_screen.dart';
import '../../features/rides/presentation/screens/live_ride_screen.dart';
import '../../features/rides/presentation/screens/match_found_screen.dart';
import '../../features/rides/presentation/screens/offer_ride_screen.dart';
import '../../features/rides/presentation/screens/searching_screen.dart';

class AppRoutes {
  AppRoutes._();

  static const splash = '/splash';
  static const signIn = '/sign-in';
  static const verify = '/verify';
  static const roleSelect = '/role';
  static const home = '/home';
  static const comingSoon = '/coming-soon';
  static const admin = '/admin';
  static const helpFaq = '/help';
  static const privacySecurity = '/privacy';
  static const offerRide = '/offer-ride';
  static const liveRide = '/live-ride/:rideId';
  static const notifications = '/notifications';
  static const profile = '/profile';
  static const findRide = '/find-ride';
  static const searching = '/searching';
  static const matchFound = '/match-found';
  static const connect = '/connect/:matchId';
}

/// Routes reachable without a signed-in session. Every other route redirects
/// to sign-in if there's no active Supabase session — previously every
/// route (including `/admin` and `/connect/:matchId`) was reachable while
/// signed out, relying entirely on each screen individually (and
/// inconsistently) checking `session == null` itself.
const _publicRoutes = {
  AppRoutes.splash,
  AppRoutes.signIn,
  AppRoutes.verify,
  AppRoutes.roleSelect,
};

String? _authRedirect(BuildContext context, GoRouterState state) {
  final isSignedIn = Supabase.instance.client.auth.currentSession != null;
  final isPublicRoute = _publicRoutes.contains(state.matchedLocation);
  if (!isSignedIn && !isPublicRoute) return AppRoutes.signIn;
  return null;
}

final appRouter = GoRouter(
  initialLocation: AppRoutes.splash,
  redirect: _authRedirect,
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
      path: AppRoutes.admin,
      builder: (context, state) => const AdminScreen(),
    ),
    GoRoute(
      path: AppRoutes.comingSoon,
      builder: (context, state) => ComingSoonScreen(
        title: state.uri.queryParameters['title'] ?? 'Coming soon',
      ),
    ),
    GoRoute(
      path: AppRoutes.helpFaq,
      builder: (context, state) => const HelpFaqScreen(),
    ),
    GoRoute(
      path: AppRoutes.privacySecurity,
      builder: (context, state) => const PrivacySecurityScreen(),
    ),
    GoRoute(
      path: AppRoutes.offerRide,
      builder: (context, state) => const OfferRideScreen(),
    ),
    GoRoute(
      path: AppRoutes.liveRide,
      builder: (context, state) => LiveRideScreen(
        rideId: state.pathParameters['rideId']!,
      ),
    ),
    GoRoute(
      path: AppRoutes.notifications,
      builder: (context, state) => const NotificationsScreen(),
    ),
    GoRoute(
      path: AppRoutes.profile,
      builder: (context, state) => const ProfileScreen(),
    ),
    GoRoute(
      path: AppRoutes.findRide,
      builder: (context, state) => const FindRideScreen(),
    ),
    GoRoute(
      path: AppRoutes.searching,
      builder: (context, state) => const SearchingScreen(),
    ),
    GoRoute(
      path: AppRoutes.matchFound,
      builder: (context, state) => const MatchFoundScreen(),
    ),
    GoRoute(
      path: AppRoutes.connect,
      builder: (context, state) => ConnectScreen(
        matchId: state.pathParameters['matchId']!,
      ),
    ),
  ],
);
