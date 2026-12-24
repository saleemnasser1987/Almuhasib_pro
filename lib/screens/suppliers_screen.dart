import 'package:flutter/material.dart';
import '../repositories/parties_repository.dart';
import 'party_screen.dart';

class SuppliersScreen extends StatelessWidget {
  const SuppliersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const PartyScreen(
      partyType: PartyType.supplier,
      title: 'الموردون',
    );
  }
}
