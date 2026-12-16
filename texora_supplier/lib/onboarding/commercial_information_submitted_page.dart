import 'package:flutter/material.dart';
import 'package:texora_supplier/supplier_paths.dart';

import 'supplier_application_submitted_page.dart';

class CommercialInformationSubmittedPage extends StatelessWidget {
  const CommercialInformationSubmittedPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const SubmittedResultPage(
      title: 'Commercial Information Submitted',
      heading: 'Thank you for submitting commercial information',
      description:
          'Your documents have been received successfully and are currently under review by our team.',
      notification:
          'You will receive an email notification once your documents are approved, along with your supplier ID.',
      primaryButtonRoute: SupplierPaths.landingAsset,
      footerLinkRoute: SupplierPaths.loginAsset,
    );
  }
}
