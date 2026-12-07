import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import '../../core/i18n.dart';
import '../../core/widgets.dart';

class ReportPdfPreviewScreen extends StatelessWidget {
  final Uint8List bytes;
  final String title;
  final String filename;

  const ReportPdfPreviewScreen({super.key, required this.bytes, required this.title, required this.filename});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: PdfPreview(
      build: (_) async => bytes,
      pdfFileName: filename,
      canChangeOrientation: false,
      canChangePageFormat: false,
      canDebug: false,
      actions: [
        IconButton(
          tooltip: context.tr('cycle.savePdf'),
          icon: const Icon(Icons.download_outlined),
          onPressed: () async {
            final file = await FilePicker.saveFile(
              fileName: filename,
              bytes: bytes,
              mimeType: 'application/pdf',
              dialogTitle: context.tr('cycle.savePdf'),
            );
            if (file != null && context.mounted) toast(context, context.tr('cycle.pdfSaved'));
          },
        ),
        IconButton(
          tooltip: context.tr('cycle.sharePdf'),
          icon: const Icon(Icons.share_outlined),
          onPressed: () => Printing.sharePdf(bytes: bytes, filename: filename),
        ),
        IconButton(
          tooltip: context.tr('cycle.printPdf'),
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
