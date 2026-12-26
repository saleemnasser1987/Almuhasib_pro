import 'package:flutter/material.dart';
import 'accounts_screen.dart';
import 'maintenance_screen.dart';
import 'parts_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    const bg = Color(0xFF090A0D);
    const card = Color(0xFF13161D);
    const gold = Color(0xFFD4AF37);
    const green = Color(0xFF00D99A);
    const blue = Color(0xFF2196F3);

    final tiles = [
      (
        title: 'إدارة الحسابات',
        subtitle: 'قيود اليومية • دليل الحسابات • PDF',
        icon: Icons.account_balance_wallet,
        color: gold,
        screen: const AccountsScreen(),
      ),
      (
        title: 'ورشة الصيانة',
        subtitle: 'صيانة الزبائن وجوالات المحل',
        icon: Icons.build_circle,
        color: green,
        screen: const MaintenanceScreen(),
      ),
      (
        title: 'قطع الغيار',
        subtitle: 'المخزون والتشليح وتفكيك الجوالات',
        icon: Icons.memory,
        color: blue,
        screen: const PartsScreen(),
      ),
    ];

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: bg,
        appBar: AppBar(
          backgroundColor: bg,
          elevation: 0,
          centerTitle: true,
          title: const Text(
            'المحاسب برو',
            style: TextStyle(color: gold, fontWeight: FontWeight.bold),
          ),
        ),
        body: ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: tiles.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (context, i) {
            final t = tiles[i];
            return InkWell(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => t.screen),
              ),
              borderRadius: BorderRadius.circular(18),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: card,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Colors.white10),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 24,
                      backgroundColor: t.color.withValues(alpha: 0.16),
                      child: Icon(t.icon, color: t.color),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t.title,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            t.subtitle,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_left, color: gold),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
