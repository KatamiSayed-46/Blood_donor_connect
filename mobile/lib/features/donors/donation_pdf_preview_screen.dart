import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import '../../core/i18n.dart';
import '../../core/widgets.dart';

class DonationPdfPreviewScreen extends StatelessWidget {
  final Uint8List bytes;

  const DonationPdfPreviewScreen({super.key, required this.bytes});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.tr('cycle.pdfPreview'))),
    body: PdfPreview(
      build: (_) async => bytes,
      pdfFileName: 'donation_history.pdf',
      canChangeOrientation: false,
      canChangePageFormat: false,
      canDebug: false,
      actions: [
        IconButton(
          tooltip: context.tr('cycle.savePdf'),
          icon: const Icon(Icons.download_outlined),
          onPressed: () async {
            final file = await FilePicker.saveFile(
              fileName: 'donation_history.pdf',
              bytes: bytes,
              mimeType: 'application/pdf',
              dialogTitle: context.tr('cycle.savePdf'),
            );
            if (file != null && context.mounted) toast(context, context.tr('cycle.pdfSaved'));
          },
        ),
        IconButton(
          tooltip: 'Share PDF',
          icon: const Icon(Icons.share_outlined),
          onPressed: () => Printing.sharePdf(bytes: bytes, filename: 'donation_history.pdf'),
        ),
        IconButton(
          tooltip: 'Print PDF',
          icon: const Icon(Icons.print_outlined),
          onPressed: () => Printing.layoutPdf(onLayout: (_) async => bytes),
        ),
      ],
      onError: (context, error) => StateView(
        icon: Icons.picture_as_pdf_outlined,
        title: context.tr('error.loadFailed'),
        message: errorText(context, error),
      ),
    ),
  );
}
