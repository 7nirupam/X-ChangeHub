import '../../core/design_system/scenes.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/growth.dart';
import '../growth/dashboard.dart';
import '../growth/learn.dart';
import '../exchange/exchanges_screen.dart';
import '../freelance/marketplace_screen.dart';
import '../profile/profile_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.guest = false});
  final bool guest;
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  int index = 0;
  late final Growth hub;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    hub = widget.guest ? Growth(true) : context.read<Growth>();
    hub.load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        ModalRoute.of(context)?.isCurrent == true)
      hub.load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (widget.guest) hub.dispose();
    super.dispose();
  }

  void select(int i) => setState(() => index = i);
  @override
  Widget build(BuildContext context) {
    final guest = widget.guest;
    final pages = IndexedStack(
      index: index,
      children: [
        Dashboard(hub, select),
        if (guest) GuestPeers(hub) else const ExchangesScreen(),
        Learn(hub),
        if (guest) GuestMarket(hub) else const MarketplaceScreen(),
        if (guest) GuestAccount(hub) else const ProfileScreen(),
      ],
    );
    return LayoutBuilder(
      builder: (context, bounds) {
        if (bounds.maxWidth >= 600) {
          return Scaffold(
            body: Row(
              children: [
                NavigationRail(
                  selectedIndex: index,
                  onDestinationSelected: select,
                  labelType: NavigationRailLabelType.all,
                  destinations: const [
                    NavigationRailDestination(
                      icon: Icon(Icons.home_outlined),
                      selectedIcon: Icon(Icons.home_rounded),
                      label: Text('Home'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.swap_horiz_rounded),
                      label: Text('Exchange'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.auto_awesome_outlined),
                      selectedIcon: Icon(Icons.auto_awesome),
                      label: Text('Learn'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.storefront_outlined),
                      label: Text('Market'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.person_outline_rounded),
                      label: Text('Profile'),
                    ),
                  ],
                ),
                Expanded(child: pages),
              ],
            ),
          );
        }
        return Scaffold(
          body: pages,
          bottomNavigationBar: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 2, 8, 8),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(28),
                child: NavigationBar(
                  height: 72,
                  selectedIndex: index,
                  onDestinationSelected: select,
                  backgroundColor: Colors.white,
                  indicatorColor: [lilac, mint, sun, peach, sky][index],
                  destinations: const [
                    NavigationDestination(
                      icon: Icon(Icons.home_outlined),
                      selectedIcon: Icon(Icons.home_rounded),
                      label: 'Home',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.swap_horiz_rounded),
                      label: 'Exchange',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.auto_awesome_outlined),
                      selectedIcon: Icon(Icons.auto_awesome),
                      label: 'Learn',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.storefront_outlined),
                      label: 'Market',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.person_outline_rounded),
                      label: 'Profile',
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
