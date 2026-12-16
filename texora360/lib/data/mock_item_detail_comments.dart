import '../models/item_detail_comment_model.dart';

const List<DetailField> mockOperationalBreakdownDetails = [
  DetailField('Item Name:', 'Long Sleeve Shirt'),
  DetailField('SMV:', '18.00'),
  DetailField('MC/Line:', '48'),
  DetailField('Manpower /Line:', '51'),
  DetailField('100% Target:', '2000.00 pcs'),
  DetailField('Average Efficiency:', '45%'),
  DetailField('Required Day:', '10.5'),
  DetailField('Average Production/Day:', '1200 Pcs'),
];

const List<DetailField> mockFabricDetails = [
  DetailField('Item Name:', 'Non Iron Plain Weave Fabrics'),
  DetailField('Description:', '58*33 CM'),
  DetailField('Source:', 'Nominated'),
  DetailField('UM:', 'PC'),
  DetailField('Wastage:', '1%'),
  DetailField('Consumption:', '0.200 PC'),
  DetailField('Price:', '\$0.0000'),
  DetailField('Required Quantity:', '1109y'),
  DetailField('Amount:', '\$0.00'),
  DetailField('Cost%:', '0.00%'),
];

const List<DetailField> mockSupplierDetails = [
  DetailField('Source:', 'Nominated'),
  DetailField('Offer Price:', '\$0.01968'),
  DetailField('Negotiated Price:', '\$0.01968'),
  DetailField('Approved Price:', '\$0.01500', highlight: true),
  DetailField('Approved Value:', '\$1,000.00', highlight: true),
  DetailField('Variance:', '-\$1,000.00 (-34.40 %)', highlight: true),
  DetailField('Offer Date:', '15 Oct 2026'),
  DetailField('Delivery Date:', '15 Oct 2026'),
  DetailField('Collected By:', 'Md. Mahatab'),
  DetailField('Rating:', '★ 4.5'),
];

const List<DetailFileAttachment> mockSupplierAttachments = [
  DetailFileAttachment(label: 'Order sheet.xlsm', type: DetailFileType.excel),
  DetailFileAttachment(label: 'Initial Project Proposal.pdf', type: DetailFileType.pdf),
];

const List<CommentEntry> mockItemDetailComments = [
  CommentEntry(
    authorName: 'Mr. Hossain',
    authorRole: 'Audit',
    ticketRef: '#G26-585',
    text: 'Reference site about Lorem Ipsum, giving information on its origins, as well as a random Lipsum generator.',
    timeAgo: '2 hours ago',
  ),
  CommentEntry(
    authorName: 'Mr. Hossain',
    authorRole: 'Audit',
    ticketRef: '#G26-585',
    text: 'Reference site about Lorem Ipsum, giving information on its origins, as well as a random Lipsum generator.',
    imageAsset: 'assets/images/cloth.png',
    timeAgo: '2 hours ago',
  ),
];
