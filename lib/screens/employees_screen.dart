import 'package:flutter/material.dart';
import '../repositories/parties_repository.dart';
import 'party_screen.dart';

class EmployeesScreen extends StatelessWidget {
  const EmployeesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const PartyScreen(
      partyType: PartyType.employee,
      title: 'الموظفون',
    );
  }
}
