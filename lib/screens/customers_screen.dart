import 'package:flutter/material.dart';
import '../repositories/parties_repository.dart';
import 'party_screen.dart';

class CustomersScreen extends StatelessWidget {
  const CustomersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const PartyScreen(
      partyType: PartyType.customer,
      title: 'العملاء',
    );
  }
}
