import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:scapematch/app/desktop_nav.dart';
import 'package:scapematch/app/scape_tabs.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/app_scaffold.dart';
import 'package:scapematch/core/ui/window_class.dart';

/// No site, telas fora do shell repetem o menu. Dentro dele a barra já
/// está no [AppShell], então o filho segue sem uma segunda faixa.
class ScapeOutsideShellTabs extends StatelessWidget {
  const ScapeOutsideShellTabs({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!isScapeDesktop(context)) return child;
    if (context.findAncestorWidgetOfExactType<AppShell>() != null) {
      return child;
    }
    return Scaffold(
      body: Column(
        children: [
          ScapeDesktopBar(
            selectedIndex: -1,
            onSelected: (index) => goScapeTab(context, index),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}

/// Navegação do jogador.
///
/// No celular, a barra fica embaixo: Home, Perto de você, Meus grupos, Conta.
/// No site, o mesmo menu fica no topo, ao lado da marca, e o conteúdo usa
/// a largura da janela. O índice segue os ramos do [StatefulShellRoute].
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  void _go(BuildContext context, int index) {
    goScapeTab(context, index);
  }

  @override
  Widget build(BuildContext context) {
    final desktop = isScapeDesktop(context);
    return RepaintBoundary(
      key: AppKeys.appFrame,
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: desktop
            ? Column(
                children: [
                  ScapeDesktopBar(
                    selectedIndex: navigationShell.currentIndex,
                    onSelected: (index) => _go(context, index),
                  ),
                  Expanded(child: navigationShell),
                ],
              )
            : navigationShell,
        bottomNavigationBar: desktop ? null : _phoneBar(context),
      ),
    );
  }

  Widget _phoneBar(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ColoredBox(
      color: scheme.surface,
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppScaffold.maxWidth),
            child: NavigationBar(
              selectedIndex: navigationShell.currentIndex,
              onDestinationSelected: (index) => _go(context, index),
              destinations: [
                for (final tab in scapeTabs)
                  NavigationDestination(
                    key: tab.key,
                    icon: Icon(tab.icon),
                    selectedIcon: Icon(tab.selectedIcon),
                    label: tab.label,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
