import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';
import 'package:go_router/go_router.dart';
import 'package:page_transition/page_transition.dart';
import 'package:provider/provider.dart';

import '/backend/supabase/supabase.dart';

import '/auth/base_auth_user_provider.dart';

import '/main.dart';
import '/flutter_flow/flutter_flow_theme.dart';
import '/flutter_flow/lat_lng.dart';
import '/flutter_flow/place.dart';
import '/flutter_flow/flutter_flow_util.dart';
import 'serialization_util.dart';

import '/index.dart';

export 'package:go_router/go_router.dart';
export 'serialization_util.dart';

const kTransitionInfoKey = '__transition_info__';

GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

class AppStateNotifier extends ChangeNotifier {
  AppStateNotifier._();

  static AppStateNotifier? _instance;
  static AppStateNotifier get instance => _instance ??= AppStateNotifier._();

  BaseAuthUser? initialUser;
  BaseAuthUser? user;
  bool showSplashImage = true;
  String? _redirectLocation;

  /// Determines whether the app will refresh and build again when a sign
  /// in or sign out happens. This is useful when the app is launched or
  /// on an unexpected logout. However, this must be turned off when we
  /// intend to sign in/out and then navigate or perform any actions after.
  /// Otherwise, this will trigger a refresh and interrupt the action(s).
  bool notifyOnAuthChange = true;

  bool get loading => user == null || showSplashImage;
  bool get loggedIn => user?.loggedIn ?? false;
  bool get initiallyLoggedIn => initialUser?.loggedIn ?? false;
  bool get shouldRedirect => loggedIn && _redirectLocation != null;

  String getRedirectLocation() => _redirectLocation!;
  bool hasRedirect() => _redirectLocation != null;
  void setRedirectLocationIfUnset(String loc) => _redirectLocation ??= loc;
  void clearRedirectLocation() => _redirectLocation = null;

  /// Mark as not needing to notify on a sign in / out when we intend
  /// to perform subsequent actions (such as navigation) afterwards.
  void updateNotifyOnAuthChange(bool notify) => notifyOnAuthChange = notify;

  void update(BaseAuthUser newUser) {
    final shouldUpdate =
        user?.uid == null || newUser.uid == null || user?.uid != newUser.uid;
    initialUser ??= newUser;
    user = newUser;
    // Refresh the app on auth change unless explicitly marked otherwise.
    // No need to update unless the user has changed.
    if (notifyOnAuthChange && shouldUpdate) {
      notifyListeners();
    }
    // Once again mark the notifier as needing to update on auth change
    // (in order to catch sign in / out events).
    updateNotifyOnAuthChange(true);
  }

  void stopShowingSplashImage() {
    showSplashImage = false;
    notifyListeners();
  }
}

GoRouter createRouter(AppStateNotifier appStateNotifier) => GoRouter(
      initialLocation: '/',
      debugLogDiagnostics: true,
      refreshListenable: appStateNotifier,
      navigatorKey: appNavigatorKey,
      errorBuilder: (context, state) =>
          appStateNotifier.loggedIn ? HomeWidget() : LoginWidget(),
      routes: [
        FFRoute(
          name: '_initialize',
          path: '/',
          requireAuth: false,
          builder: (context, _) =>
              appStateNotifier.loggedIn ? HomeWidget() : LoginWidget(),
        ),
        FFRoute(
          name: RegisterWidget.routeName,
          path: RegisterWidget.routePath,
          requireAuth: false,
          builder: (context, params) => RegisterWidget(
            invitation: params.getParam(
              'invitation',
              ParamType.String,
            ),
          ),
        ),
        FFRoute(
          name: LoginWidget.routeName,
          path: LoginWidget.routePath,
          requireAuth: false,
          builder: (context, params) => LoginWidget(),
        ),
        FFRoute(
          name: HomeWidget.routeName,
          path: HomeWidget.routePath,
          builder: (context, params) => HomeWidget(),
        ),
        FFRoute(
          name: P2pWidget.routeName,
          path: P2pWidget.routePath,
          builder: (context, params) => P2pWidget(),
        ),
        FFRoute(
          name: P2pdetailsWidget.routeName,
          path: P2pdetailsWidget.routePath,
          builder: (context, params) => P2pdetailsWidget(
            autoId: params.getParam(
              'autoId',
              ParamType.int,
            ),
            nom: params.getParam(
              'nom',
              ParamType.String,
            ),
            cycle: params.getParam(
              'cycle',
              ParamType.int,
            ),
            taux: params.getParam(
              'taux',
              ParamType.String,
            ),
            rendement: params.getParam(
              'rendement',
              ParamType.double,
            ),
          ),
        ),
        FFRoute(
          name: ConfirmAchatWidget.routeName,
          path: ConfirmAchatWidget.routePath,
          builder: (context, params) => ConfirmAchatWidget(
            productId: params.getParam(
              'productId',
              ParamType.int,
            ),
            nom: params.getParam(
              'nom',
              ParamType.String,
            ),
            image: params.getParam(
              'image',
              ParamType.String,
            ),
            montant: params.getParam(
              'montant',
              ParamType.int,
            ),
            revenu: params.getParam(
              'revenu',
              ParamType.int,
            ),
            periode: params.getParam(
              'periode',
              ParamType.String,
            ),
            temps: params.getParam(
              'temps',
              ParamType.int,
            ),
            taux: params.getParam(
              'taux',
              ParamType.String,
            ),
          ),
        ),
        FFRoute(
          name: MinerWidget.routeName,
          path: MinerWidget.routePath,
          builder: (context, params) => MinerWidget(),
        ),
        FFRoute(
          name: CommunauteWidget.routeName,
          path: CommunauteWidget.routePath,
          builder: (context, params) => CommunauteWidget(),
        ),
        FFRoute(
          name: ActifsWidget.routeName,
          path: ActifsWidget.routePath,
          builder: (context, params) => ActifsWidget(),
        ),
        FFRoute(
          name: RechargeWidget.routeName,
          path: RechargeWidget.routePath,
          builder: (context, params) => RechargeWidget(),
        ),
        FFRoute(
          name: MtnWidget.routeName,
          path: MtnWidget.routePath,
          builder: (context, params) => MtnWidget(
            numeroDepot: params.getParam('numeroDepot', ParamType.String),
            montant: params.getParam(
              'montant',
              ParamType.int,
            ),
          ),
        ),
        FFRoute(
          name: OrangeWidget.routeName,
          path: OrangeWidget.routePath,
          builder: (context, params) => OrangeWidget(
            numeroDepot: params.getParam('numeroDepot', ParamType.String),
            montant: params.getParam(
              'montant',
              ParamType.int,
            ),
          ),
        ),
        FFRoute(
          name: UsdtWidget.routeName,
          path: UsdtWidget.routePath,
          builder: (context, params) => UsdtWidget(
            montant: params.getParam(
              'montant',
              ParamType.int,
            ),
          ),
        ),
        FFRoute(
          name: HistoriqueWidget.routeName,
          path: HistoriqueWidget.routePath,
          builder: (context, params) => HistoriqueWidget(),
        ),
        FFRoute(
          name: RetraitWidget.routeName,
          path: RetraitWidget.routePath,
          builder: (context, params) => RetraitWidget(),
        ),
        FFRoute(
          name: ServiceWidget.routeName,
          path: ServiceWidget.routePath,
          builder: (context, params) => ServiceWidget(),
        ),
        FFRoute(
          name: EquipeWidget.routeName,
          path: EquipeWidget.routePath,
          builder: (context, params) => EquipeWidget(),
        ),
        FFRoute(
          name: BonusWidget.routeName,
          path: BonusWidget.routePath,
          builder: (context, params) => BonusWidget(),
        ),
        FFRoute(
          name: BonusJourWidget.routeName,
          path: BonusJourWidget.routePath,
          builder: (context, params) => BonusJourWidget(),
        ),
        FFRoute(
          name: SettingsWidget.routeName,
          path: SettingsWidget.routePath,
          builder: (context, params) => SettingsWidget(),
        ),
        FFRoute(
          name: LotteriePageWidget.routeName,
          path: LotteriePageWidget.routePath,
          builder: (context, params) => LotteriePageWidget(),
        ),
        FFRoute(
          name: GainsCmWidget.routeName,
          path: GainsCmWidget.routePath,
          builder: (context, params) => GainsCmWidget(),
        ),
        FFRoute(
          name: BalanceAdminWidget.routeName,
          path: BalanceAdminWidget.routePath,
          builder: (context, params) => BalanceAdminWidget(),
        ),
      ].map((r) => r.toRoute(appStateNotifier)).toList(),
    );

extension NavParamExtensions on Map<String, String?> {
  Map<String, String> get withoutNulls => Map.fromEntries(
        entries
            .where((e) => e.value != null)
            .map((e) => MapEntry(e.key, e.value!)),
      );
}

extension NavigationExtensions on BuildContext {
  void goNamedAuth(
    String name,
    bool mounted, {
    Map<String, String> pathParameters = const <String, String>{},
    Map<String, String> queryParameters = const <String, String>{},
    Object? extra,
    bool ignoreRedirect = false,
  }) =>
      !mounted || GoRouter.of(this).shouldRedirect(ignoreRedirect)
          ? null
          : goNamed(
              name,
              pathParameters: pathParameters,
              queryParameters: queryParameters,
              extra: extra,
            );

  void pushNamedAuth(
    String name,
    bool mounted, {
    Map<String, String> pathParameters = const <String, String>{},
    Map<String, String> queryParameters = const <String, String>{},
    Object? extra,
    bool ignoreRedirect = false,
  }) =>
      !mounted || GoRouter.of(this).shouldRedirect(ignoreRedirect)
          ? null
          : pushNamed(
              name,
              pathParameters: pathParameters,
              queryParameters: queryParameters,
              extra: extra,
            );

  void safePop() {
    // If there is only one route on the stack, navigate to the initial
    // page instead of popping.
    if (canPop()) {
      pop();
    } else {
      go('/');
    }
  }
}

extension GoRouterExtensions on GoRouter {
  AppStateNotifier get appState => AppStateNotifier.instance;
  void prepareAuthEvent([bool ignoreRedirect = false]) =>
      appState.hasRedirect() && !ignoreRedirect
          ? null
          : appState.updateNotifyOnAuthChange(false);
  bool shouldRedirect(bool ignoreRedirect) =>
      !ignoreRedirect && appState.hasRedirect();
  void clearRedirectLocation() => appState.clearRedirectLocation();
  void setRedirectLocationIfUnset(String location) =>
      appState.updateNotifyOnAuthChange(false);
}

extension _GoRouterStateExtensions on GoRouterState {
  Map<String, dynamic> get extraMap =>
      extra != null ? extra as Map<String, dynamic> : {};
  Map<String, dynamic> get allParams => <String, dynamic>{}
    ..addAll(pathParameters)
    ..addAll(uri.queryParameters)
    ..addAll(extraMap);
  TransitionInfo get transitionInfo => extraMap.containsKey(kTransitionInfoKey)
      ? extraMap[kTransitionInfoKey] as TransitionInfo
      : TransitionInfo.appDefault();
}

class FFParameters {
  FFParameters(this.state, [this.asyncParams = const {}]);

  final GoRouterState state;
  final Map<String, Future<dynamic> Function(String)> asyncParams;

  Map<String, dynamic> futureParamValues = {};

  // Parameters are empty if the params map is empty or if the only parameter
  // present is the special extra parameter reserved for the transition info.
  bool get isEmpty =>
      state.allParams.isEmpty ||
      (state.allParams.length == 1 &&
          state.extraMap.containsKey(kTransitionInfoKey));
  bool isAsyncParam(MapEntry<String, dynamic> param) =>
      asyncParams.containsKey(param.key) && param.value is String;
  bool get hasFutures => state.allParams.entries.any(isAsyncParam);
  Future<bool> completeFutures() => Future.wait(
        state.allParams.entries.where(isAsyncParam).map(
          (param) async {
            final doc = await asyncParams[param.key]!(param.value)
                .onError((_, __) => null);
            if (doc != null) {
              futureParamValues[param.key] = doc;
              return true;
            }
            return false;
          },
        ),
      ).onError((_, __) => [false]).then((v) => v.every((e) => e));

  dynamic getParam<T>(
    String paramName,
    ParamType type, {
    bool isList = false,
  }) {
    if (futureParamValues.containsKey(paramName)) {
      return futureParamValues[paramName];
    }
    if (!state.allParams.containsKey(paramName)) {
      return null;
    }
    final param = state.allParams[paramName];
    // Got parameter from `extras`, so just directly return it.
    if (param is! String) {
      return param;
    }
    // Return serialized value.
    return deserializeParam<T>(
      param,
      type,
      isList,
    );
  }
}

class FFRoute {
  const FFRoute({
    required this.name,
    required this.path,
    required this.builder,
    this.requireAuth = true,
    this.asyncParams = const {},
    this.routes = const [],
  });

  final String name;
  final String path;
  final bool requireAuth;
  final Map<String, Future<dynamic> Function(String)> asyncParams;
  final Widget Function(BuildContext, FFParameters) builder;
  final List<GoRoute> routes;

  GoRoute toRoute(AppStateNotifier appStateNotifier) => GoRoute(
        name: name,
        path: path,
        redirect: (context, state) {
          if (appStateNotifier.shouldRedirect) {
            final redirectLocation = appStateNotifier.getRedirectLocation();
            appStateNotifier.clearRedirectLocation();
            return redirectLocation;
          }

          if (requireAuth && !appStateNotifier.loggedIn) {
            appStateNotifier.setRedirectLocationIfUnset(state.uri.toString());
            return '/login';
          }
          return null;
        },
        pageBuilder: (context, state) {
          fixStatusBarOniOS16AndBelow(context);
          final ffParams = FFParameters(state, asyncParams);
          final page = ffParams.hasFutures
              ? FutureBuilder(
                  future: ffParams.completeFutures(),
                  builder: (context, _) => builder(context, ffParams),
                )
              : builder(context, ffParams);
          final child = appStateNotifier.loading
              ? Center(
                  child: SizedBox(
                    width: 30.0,
                    height: 30.0,
                    child: SpinKitSpinningCircle(
                      color: FlutterFlowTheme.of(context).warning,
                      size: 30.0,
                    ),
                  ),
                )
              : page;

          final transitionInfo = state.transitionInfo;
          // Main tabs replace one another; no outgoing-page animation or
          // platform-view transition should delay the new tab.
          if ({
            HomeWidget.routeName,
            P2pWidget.routeName,
            MinerWidget.routeName,
            CommunauteWidget.routeName,
            ActifsWidget.routeName,
          }.contains(state.name)) {
            return NoTransitionPage(
              key: state.pageKey, name: state.name, child: child,
            );
          }
          return transitionInfo.hasTransition
              ? CustomTransitionPage(
                  key: state.pageKey,
                  name: state.name,
                  child: child,
                  transitionDuration: transitionInfo.duration,
                  transitionsBuilder:
                      (context, animation, secondaryAnimation, child) =>
                          PageTransition(
                    type: transitionInfo.transitionType,
                    duration: transitionInfo.duration,
                    reverseDuration: transitionInfo.duration,
                    alignment: transitionInfo.alignment,
                    child: child,
                  ).buildTransitions(
                    context,
                    animation,
                    secondaryAnimation,
                    child,
                  ),
                )
              : MaterialPage(
                  key: state.pageKey, name: state.name, child: child);
        },
        routes: routes,
      );
}

class TransitionInfo {
  const TransitionInfo({
    required this.hasTransition,
    this.transitionType = PageTransitionType.fade,
    this.duration = const Duration(milliseconds: 300),
    this.alignment,
  });

  final bool hasTransition;
  final PageTransitionType transitionType;
  final Duration duration;
  final Alignment? alignment;

  static TransitionInfo appDefault() => TransitionInfo(hasTransition: false);
}

class RootPageContext {
  const RootPageContext(this.isRootPage, [this.errorRoute]);
  final bool isRootPage;
  final String? errorRoute;

  static bool isInactiveRootPage(BuildContext context) {
    final rootPageContext = context.read<RootPageContext?>();
    final isRootPage = rootPageContext?.isRootPage ?? false;
    final location = GoRouterState.of(context).uri.toString();
    return isRootPage &&
        location != '/' &&
        location != rootPageContext?.errorRoute;
  }

  static Widget wrap(Widget child, {String? errorRoute}) => Provider.value(
        value: RootPageContext(true, errorRoute),
        child: child,
      );
}

extension GoRouterLocationExtension on GoRouter {
  String getCurrentLocation() {
    final RouteMatch lastMatch = routerDelegate.currentConfiguration.last;
    final RouteMatchList matchList = lastMatch is ImperativeRouteMatch
        ? lastMatch.matches
        : routerDelegate.currentConfiguration;
    return matchList.uri.toString();
  }
}
