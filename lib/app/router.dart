import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:scapematch/app/app_shell.dart';
import 'package:scapematch/app/page_transition.dart';
import 'package:scapematch/features/account/presentation/account_destination_screen.dart';
import 'package:scapematch/features/account/presentation/account_screen.dart';
import 'package:scapematch/features/auth/presentation/auth_controller.dart';
import 'package:scapematch/features/auth/presentation/auth_return.dart';
import 'package:scapematch/features/auth/data/google_oauth.dart';
import 'package:scapematch/features/auth/presentation/complete_signup_screen.dart';
import 'package:scapematch/features/auth/presentation/login_screen.dart';
import 'package:scapematch/features/auth/presentation/signup_screen.dart';
import 'package:scapematch/features/groups/presentation/invite_screen.dart';
import 'package:scapematch/features/catalog/presentation/popular_rooms_screen.dart';
import 'package:scapematch/features/catalog/presentation/room_category_screen.dart';
import 'package:scapematch/features/catalog/presentation/house_profile_screen.dart';
import 'package:scapematch/features/catalog/presentation/unclaimed_house_screen.dart';
import 'package:scapematch/features/referral/presentation/refer_house_screen.dart';
import 'package:scapematch/features/catalog/presentation/room_detail_screen.dart';
import 'package:scapematch/features/catalog/presentation/room_groups_screen.dart';
import 'package:scapematch/features/groups/presentation/create_group_screen.dart';
import 'package:scapematch/features/groups/presentation/group_detail_screen.dart';
import 'package:scapematch/features/groups/presentation/my_groups_screen.dart';
import 'package:scapematch/features/home/presentation/home_screen.dart';
import 'package:scapematch/features/map/presentation/nearby_screen.dart';
import 'package:scapematch/features/onboarding/presentation/onboarding_controller.dart';
import 'package:scapematch/features/onboarding/presentation/onboarding_screen.dart';
import 'package:scapematch/features/news/presentation/news_browse_screen.dart';
import 'package:scapematch/features/news/presentation/news_detail_screen.dart';
import 'package:scapematch/features/account/presentation/account_privacy_screen.dart';
import 'package:scapematch/features/community/presentation/notice_screen.dart';
import 'package:scapematch/features/legal/legal_screen.dart';
import 'package:scapematch/features/wallet/presentation/add_balance_screen.dart';
import 'package:scapematch/features/social/presentation/create_crew_screen.dart';
import 'package:scapematch/features/social/presentation/friend_invite_screen.dart';
import 'package:scapematch/features/social/presentation/friends_screen.dart';

/// Rotas do app.
///
/// A barra tem quatro ramos: `/` (Home), `/perto` (Perto de você),
/// `/groups/mine` (Meus grupos) e `/account` (Conta). O app real, na
/// primeira abertura, começa em `/introducao`. A demonstração abre na Home.
/// Criar grupo, o detalhe do grupo,
/// o detalhe da notícia, a lista de uma sala e as páginas da Conta abrem
/// por cima da barra. `new` continua antes de `:groupId` para a palavra não
/// virar um id. `/groups` sem sufixo volta para a Home.
final routerProvider = Provider<GoRouter>((ref) {
  // push de sala, grupo e Achar grupo grava a URL de verdade. Sem isto a
  // barra fica em `/` e um clique em Meus grupos recarrega o site na Home.
  GoRouter.optionURLReflectsImperativeAPIs = true;
  final sessionRefresh = ValueNotifier<int>(0);
  ref.listen(authSessionProvider, (previous, next) {
    if (previous?.id != next?.id ||
        previous?.googleProfilePending != next?.googleProfilePending) {
      sessionRefresh.value++;
    }
  });
  ref.onDispose(sessionRefresh.dispose);
  final router = GoRouter(
    initialLocation: '/',
    refreshListenable: sessionRefresh,
    redirect: (context, state) {
      final path = state.uri.path;
      final session = ref.read(authSessionProvider);
      if (pendingGoogleAuthNotice != null &&
          session == null &&
          path != '/login' &&
          path != '/cadastro') {
        return '/login';
      }
      final pending = session?.googleProfilePending ?? false;
      final completing = path == '/cadastro/completar';
      if (pending && !completing && !path.startsWith('/legal/')) {
        final next = state.uri.queryParameters['next'];
        if (next == null || next.isEmpty) return '/cadastro/completar';
        return '/cadastro/completar?next=${Uri.encodeQueryComponent(next)}';
      }
      if (!pending && completing) {
        return afterAuthLocation(state.uri.queryParameters['next']);
      }
      // No app real, a primeira abertura é a introdução. A demonstração
      // abre na Home. Um convite direto não passa por aqui: só `/`
      // redireciona, e só enquanto ninguém viu.
      if (path == '/' &&
          introIsFirstScreen(
            mode: ref.read(onboardingModeProvider),
            seen: ref.read(onboardingSeenProvider),
          )) {
        return '/introducao';
      }
      if (path == '/groups') {
        return '/';
      }
      // Criar grupo exige sessão. O login devolve a pessoa ao formulário.
      if (path == '/groups/new' && ref.read(authSessionProvider) == null) {
        final roomId = state.uri.queryParameters['roomId'];
        final next = Uri(
          path: '/groups/new',
          queryParameters: roomId == null || roomId.isEmpty
              ? null
              : {'roomId': roomId},
        ).toString();
        return loginLocation(next);
      }
      // Detalhe interno sem sessão vira o convite público.
      final detail = RegExp(r'^/groups/([^/]+)$').firstMatch(path);
      final id = detail?.group(1);
      if (id != null && id != 'mine' && id != 'new') {
        if (ref.read(authSessionProvider) == null) {
          return '/convite/$id';
        }
      }
      return null;
    },
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return AppShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/',
                name: 'home',
                builder: (context, state) => const HomeScreen(),
                routes: [
                  GoRoute(
                    path: 'sala/:roomId',
                    name: 'room-detail',
                    pageBuilder: (context, state) {
                      return scapePage(
                        key: state.pageKey,
                        child: RoomDetailScreen(
                          roomId: state.pathParameters['roomId']!,
                        ),
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/perto',
                name: 'nearby',
                builder: (context, state) => const NearbyScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/groups/mine',
                name: 'my-groups',
                builder: (context, state) => const MyGroupsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/account',
                name: 'account',
                builder: (context, state) => const AccountScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/introducao',
        name: 'onboarding',
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(
        path: '/convite/:groupId',
        name: 'invite',
        builder: (context, state) {
          return InviteScreen(groupId: state.pathParameters['groupId']!);
        },
      ),
      GoRoute(
        path: '/login',
        name: 'login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/cadastro',
        name: 'signup',
        builder: (context, state) => const SignupScreen(),
      ),
      GoRoute(
        path: '/cadastro/completar',
        name: 'complete-signup',
        builder: (context, state) => const CompleteSignupScreen(),
      ),
      GoRoute(
        path: '/legal/:document',
        name: 'legal',
        builder: (context, state) {
          return LegalScreen(document: state.pathParameters['document'] ?? '');
        },
      ),
      GoRoute(
        path: '/account/friends',
        name: 'friends',
        builder: (context, state) => const FriendsScreen(),
      ),
      GoRoute(
        path: '/account/crews/new',
        name: 'create-crew',
        builder: (context, state) => const CreateCrewScreen(),
      ),
      GoRoute(
        path: '/amigos/c/:code',
        name: 'friend-invite',
        builder: (context, state) {
          return FriendInviteScreen(code: state.pathParameters['code']!);
        },
      ),
      GoRoute(
        path: '/account/notices',
        name: 'notices',
        builder: (context, state) => const NoticeScreen(),
      ),
      GoRoute(
        path: '/account/data',
        name: 'account-data',
        builder: (context, state) => const AccountDataScreen(),
      ),
      GoRoute(
        path: '/account/delete',
        name: 'account-delete',
        builder: (context, state) => const AccountDeletionScreen(),
      ),
      GoRoute(
        path: '/groups/new',
        name: 'create-group',
        builder: (context, state) => CreateGroupScreen(
          prefilledRoomId: state.uri.queryParameters['roomId'],
        ),
      ),
      GoRoute(
        path: '/rooms/popular',
        name: 'popular-rooms',
        builder: (context, state) => const PopularRoomsScreen(),
      ),
      GoRoute(
        path: '/rooms/category/:category',
        name: 'room-category',
        builder: (context, state) {
          return RoomCategoryScreen(
            categoryName: state.pathParameters['category']!,
          );
        },
      ),
      GoRoute(
        path: '/rooms/:roomId/groups',
        name: 'room-groups',
        builder: (context, state) {
          return RoomGroupsScreen(roomId: state.pathParameters['roomId']!);
        },
      ),
      GoRoute(
        path: '/account/wallet/top-up',
        name: 'add-balance',
        builder: (context, state) => const AddBalanceScreen(),
      ),
      GoRoute(
        path: '/account/:destination',
        name: 'account-destination',
        builder: (context, state) {
          return AccountDestinationScreen(
            destinationName: state.pathParameters['destination']!,
          );
        },
      ),
      GoRoute(
        path: '/indicar',
        name: 'refer-house',
        pageBuilder: (context, state) {
          return scapePage(
            key: state.pageKey,
            child: ReferHouseScreen(
              initialCode: state.uri.queryParameters['codigo'] ?? '',
            ),
          );
        },
      ),
      GoRoute(
        path: '/catalogo/:catalogId',
        name: 'unclaimed-house',
        pageBuilder: (context, state) {
          return scapePage(
            key: state.pageKey,
            child: UnclaimedHouseScreen(
              catalogId: state.pathParameters['catalogId']!,
            ),
          );
        },
      ),
      // A sala da Home (`/sala/:id`) vive dentro da aba. Aberta de um grupo,
      // ela ficaria por baixo. Este caminho é a mesma tela, por cima do grupo.
      GoRoute(
        path: '/casa/:houseId',
        name: 'house-profile',
        pageBuilder: (context, state) {
          return scapePage(
            key: state.pageKey,
            child: HouseProfileScreen(
              houseId: state.pathParameters['houseId']!,
            ),
          );
        },
      ),
      GoRoute(
        path: '/salas/:roomId',
        name: 'room-from-group',
        pageBuilder: (context, state) {
          return scapePage(
            key: state.pageKey,
            child: RoomDetailScreen(roomId: state.pathParameters['roomId']!),
          );
        },
      ),
      GoRoute(
        path: '/groups/:groupId',
        name: 'group-detail',
        pageBuilder: (context, state) {
          final groupId = state.pathParameters['groupId']!;
          return scapePage(
            key: state.pageKey,
            child: GroupDetailScreen(groupId: groupId),
          );
        },
      ),
      GoRoute(
        path: '/news',
        name: 'news',
        builder: (context, state) => const NewsBrowseScreen(),
      ),
      GoRoute(
        path: '/news/:newsId',
        name: 'news-detail',
        builder: (context, state) {
          final newsId = state.pathParameters['newsId']!;
          return NewsDetailScreen(newsId: newsId);
        },
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
