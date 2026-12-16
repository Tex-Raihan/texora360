import 'dart:math' as math;
import 'dart:convert';

import 'package:flutter/material.dart';

import '../model/supplier/supplier_model.dart';
import '../utility/file_download.dart';

String _orDash(String value) => value.trim().isEmpty ? '-' : value;

/// Read-only supplier profile shown from the Supplier Info link.
class SupplierInfoDialog extends StatelessWidget {
  final Supplier supplier;

  const SupplierInfoDialog({super.key, required this.supplier});

  static const _designWidth = 1588.0;
  // Figma frame: 1588 x 1155 (hug).
  static const _designHeight = 1155.0;

  @override
  Widget build(BuildContext context) {
    final viewport = MediaQuery.sizeOf(context);
    final scale = math.min(
      1.0,
      math.min(
        (viewport.width - 12) / _designWidth,
        (viewport.height - 96) / _designHeight,
      ),
    );

    return Dialog(
      insetPadding: const EdgeInsets.fromLTRB(6, 72, 6, 24),
      backgroundColor: Colors.transparent,
      child: SizedBox(
        width: _designWidth * scale,
        height: _designHeight * scale,
        child: FittedBox(
          fit: BoxFit.contain,
          alignment: Alignment.topLeft,
          child: Container(
            width: _designWidth,
            height: _designHeight,
            decoration: BoxDecoration(
              color: const Color(0xFFFAFAFA),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 54,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 16,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Supplier Info',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w500,
                            height: 1.2,
                          ),
                        ),
                        InkWell(
                          onTap: () => Navigator.of(context).pop(),
                          child: const SizedBox(
                            width: 20,
                            height: 20,
                            child: Icon(Icons.close, size: 20),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _InfoSection(
                          title: 'General Information',
                          iconAsset: 'assets/icons/buyer_info.png',
                          items: [
                            _InfoItem(
                              'Supplier Name',
                              _orDash(supplier.supplierName),
                              Icons.group_outlined,
                            ),
                            _InfoItem(
                              'Email',
                              _orDash(supplier.email),
                              Icons.mail_outline,
                            ),
                            _InfoItem(
                              'Phone Number',
                              _orDash(supplier.phoneNumber),
                              Icons.phone_outlined,
                            ),
                            _InfoItem(
                              'Website',
                              _orDash(supplier.website),
                              Icons.language_outlined,
                            ),
                            _InfoItem(
                              'Country',
                              _orDash(supplier.country),
                              Icons.public_outlined,
                            ),
                            _InfoItem(
                              'City',
                              _orDash(supplier.city),
                              Icons.location_city_outlined,
                            ),
                            _InfoItem(
                              'Address',
                              _orDash(supplier.address),
                              Icons.location_on_outlined,
                            ),
                            _InfoItem(
                              'Number of Employees',
                              '${supplier.employeeCount}',
                              Icons.groups_outlined,
                            ),
                            _InfoItem(
                              'Factory Type',
                              _orDash(supplier.factoryType),
                              Icons.factory_outlined,
                            ),
                            _InfoItem.asset(
                              'Year of Established',
                              supplier.yearEstablished == 0
                                  ? '-'
                                  : '${supplier.yearEstablished}',
                              'assets/icons/Year of Establish.png',
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        _InfoSection(
                          height: 157,
                          title: 'Payment Information',
                          iconAsset: 'assets/icons/payment_info.png',
                          headerIconSize: 32,
                          items: [
                            _InfoItem.asset(
                              'Payment Terms',
                              _orDash(supplier.payment.paymentTerms),
                              'assets/icons/Payment Terms.png',
                            ),
                            _InfoItem.asset(
                              'Credit Days',
                              '${supplier.payment.creditDays} Days',
                              'assets/icons/Credit Days.png',
                            ),
                            _InfoItem.asset(
                              'Credit Limit',
                              '${supplier.payment.creditLimit.toStringAsFixed(2)} ${supplier.payment.currency}'
                                  .trim(),
                              'assets/icons/Credit Limit.png',
                            ),
                            _InfoItem.asset(
                              'Currency',
                              _orDash(supplier.payment.currency),
                              'assets/icons/Currency.png',
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        _InfoSection(
                          title: 'Bank Information',
                          iconAsset: 'assets/icons/bank_info.png',
                          headerIconSize: 32,
                          items: [
                            _InfoItem(
                              'Bank Name',
                              _orDash(supplier.bank.bankName),
                              Icons.account_balance_outlined,
                            ),
                            _InfoItem.asset(
                              'Branch Name',
                              _orDash(supplier.bank.branchName),
                              'assets/icons/Branch Name.png',
                            ),
                            _InfoItem(
                              'Account Holder Name',
                              _orDash(supplier.bank.accountHolderName),
                              Icons.person_outline,
                            ),
                            _InfoItem.asset(
                              'Account Number',
                              _orDash(supplier.bank.accountNumber),
                              'assets/icons/Account Number.png',
                            ),
                            _InfoItem.asset(
                              'SWIFT Code',
                              _orDash(supplier.bank.swiftCode),
                              'assets/icons/SWIFT Code.png',
                            ),
                            _InfoItem.asset(
                              'Bank Country',
                              _orDash(supplier.bank.bankCountry),
                              'assets/icons/Bank Country.png',
                            ),
                            _InfoItem.asset(
                              'Bank Account Currency',
                              _orDash(supplier.bank.currency),
                              'assets/icons/Bank Account Currency.png',
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Expanded(
                          child: _DocumentsSection(
                            documents: supplier.documents,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoSection extends StatelessWidget {
  final String title;
  final String iconAsset;
  final List<_InfoItem> items;
  final double headerIconSize;
  final double? height;
  const _InfoSection({
    required this.title,
    required this.iconAsset,
    required this.items,
    this.height,
    this.headerIconSize = 20,
  });

  @override
  Widget build(BuildContext context) => Container(
    height: height,
    padding: const EdgeInsets.only(bottom: 16),
    decoration: _sectionDecoration(),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionHeader(
          title: title,
          iconAsset: iconAsset,
          iconSize: headerIconSize,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final count = constraints.maxWidth < 700 ? 2 : 5;
              return Wrap(
                spacing: 16,
                runSpacing: 32,
                children: [
                  for (final item in items)
                    SizedBox(
                      width: (constraints.maxWidth - 16 * (count - 1)) / count,
                      child: item,
                    ),
                ],
              );
            },
          ),
        ),
      ],
    ),
  );
}

class _InfoItem extends StatelessWidget {
  final String label;
  final String value;
  final IconData? icon;
  final String? iconAsset;
  const _InfoItem(this.label, this.value, this.icon) : iconAsset = null;
  const _InfoItem.asset(this.label, this.value, this.iconAsset) : icon = null;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      iconAsset == null ? _RoundIcon(icon!) : _RoundAssetIcon(iconAsset!),
      const SizedBox(width: 8),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w400,
                color: Color(0xFF3E3E3E),
                height: 1.2,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: Color(0xFF3E3E3E),
                height: 1.2,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class _DocumentsSection extends StatelessWidget {
  final SupplierDocuments documents;
  const _DocumentsSection({required this.documents});

  static const _names = {
    SupplierDocumentSlot.tradeLicense: 'Trade License',
    SupplierDocumentSlot.tinCertificate: 'TIN Certificate',
    SupplierDocumentSlot.binVatCertificate: 'BIN',
    SupplierDocumentSlot.ircCertificate: 'IRC Certificate',
    SupplierDocumentSlot.generalBondLicense: 'Bond License',
    SupplierDocumentSlot.itemCatalog: 'Item List & catalog',
    SupplierDocumentSlot.bankCertificate: 'Bank Certificate',
    SupplierDocumentSlot.agreement: 'Agreement',
    SupplierDocumentSlot.factoryAudit: 'Factory Audit',
    SupplierDocumentSlot.businessProfile: 'Business Profile',
  };

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.only(top: 8),
    decoration: _sectionDecoration(),
    child: Column(
      children: [
        const _SectionHeader(
          title: 'Supplier Documents',
          iconAsset: 'assets/icons/supplier_doc.png',
          iconSize: 32,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final tileWidth = (constraints.maxWidth - 48) / 3;
              final entries = _names.entries.toList();
              return Column(
                children: [
                  for (var i = 0; i < entries.length; i += 3) ...[
                    if (i > 0)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 23),
                        child: Divider(
                          height: 1,
                          thickness: 1,
                          color: Color(0x1A000000),
                        ),
                      ),
                    Row(
                      children: [
                        for (var j = i; j < i + 3 && j < entries.length; j++)
                          Padding(
                            padding: EdgeInsets.only(
                              right: j % 3 == 2 ? 0 : 24,
                            ),
                            child: SizedBox(
                              width: tileWidth,
                              child: _DocumentTile(
                                entries[j].value,
                                documents.urlFor(entries[j].key),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ],
    ),
  );
}

class _DocumentTile extends StatelessWidget {
  final String label;
  final String url;
  const _DocumentTile(this.label, this.url);

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 40,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            width: 130,
            height: 40,
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.all(8),
            decoration: const BoxDecoration(
              color: Color(0x33000000),
              border: Border(
                top: BorderSide(color: Color(0x1A000000)),
                bottom: BorderSide(color: Color(0x1A000000)),
                left: BorderSide(color: Color(0x1A000000)),
              ),
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(4),
                bottomLeft: Radius.circular(4),
              ),
            ),
            child: Text(
              label,
              maxLines: 1,
              softWrap: false,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                height: 1.2,
              ),
            ),
          ),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              color: const Color(0x0D000000),
              child: Row(
                children: [
                  Image.asset('assets/icons/pdf.png', width: 14, height: 14),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      url.isEmpty ? '-' : remoteFileNameFrom(url),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10,
                        color: Color(0xFF5E5E5E),
                      ),
                    ),
                  ),
                  if (url.isNotEmpty)
                    InkWell(
                      onTap: () => downloadRemoteFile(context, url),
                      child: const Icon(
                        Icons.file_download_outlined,
                        color: Color(0xFF2084FF),
                        size: 16,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final String iconAsset;
  final double iconSize;
  const _SectionHeader({
    required this.title,
    required this.iconAsset,
    this.iconSize = 20,
  });
  @override
  Widget build(BuildContext context) => Container(
    height: 52,
    padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: Color(0x1A000000))),
    ),
    child: Row(
      children: [
        Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: Color(0x14191919),
          ),
          child: Image.asset(iconAsset, width: iconSize, height: iconSize),
        ),
        const SizedBox(width: 12),
        Text(
          title,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            height: 1.2,
            color: Color(0xFF3E3E3E),
          ),
        ),
      ],
    ),
  );
}

/// Shared icon treatment for every information row in Supplier Info.
class _RoundIcon extends StatelessWidget {
  final IconData icon;
  const _RoundIcon(this.icon);
  @override
  Widget build(BuildContext context) => Container(
    width: 40,
    height: 40,
    alignment: Alignment.center,
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      color: Color(0x14191919),
    ),
    child: Icon(icon, size: 20, color: const Color(0xFF3E3E3E)),
  );
}

class _RoundAssetIcon extends StatelessWidget {
  final String asset;
  const _RoundAssetIcon(this.asset);

  static const _usaBytes =
      'iVBORw0KGgoAAAANSUhEUgAAABQAAAAUCAYAAACNiR0NAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAGDSURBVDhPtZSxS0JRFMbPzSgDIyurISzs+XyaoKAVjQ2BYw2B5WCY6LsvxaX8A9paAmlpCaStpSloEbKotT+gpaU/oHBweMJHvBuVvSB7Pvvgg8u58LvnOxwuUZscEj+l6YzukFTd4Vd1h5TTa86oXhuK/G5nJN3OofPLuygLqSBFRaulgxQOGkiARpOou2J/9hfRAIxvYSNzIGCGWJCDAu9nKyIK8OprowGaSosORVHh2NmrwDOfwU183ZLpAzAWKyJZOhbni6tbkGyMgKPuilsysaCGCf8mmAGQVVzfP4BkDu9iEZ54yZyooyhVqoC8WTBlF0wugvk1DPsyYLKGvpCGx6OqJRPRKpg/B/LlMLdShjtawOwSBwW7jEwzWZQPz0CKJgALiX2wQA7ucB40mTYn6ihqNpsCxKQ8BkfWxBzFhbFKCsfL07Mlix3UyifoDxe+rQ3RMsid+hGpk8Xa9FK9B5pbtuved2gu2NW/RN42v2JH4js0F+3o8481t96NDc4bkdhOsjKolKgAAAAASUVORK5CYII=';
  static const _yearBytes =
      'iVBORw0KGgoAAAANSUhEUgAAABQAAAAUCAYAAACNiR0NAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAADcSURBVDhPxZPBDcMwCEWzgXuxgFtH6AgZoZs0I3SkbpBROkJHaIVlJEyxg095EoqdD5gYsixnQERfMauFkWAAWNn0O7s+RJx7QUd6AwA8AeCq9mvvk4norfddVAUfq/GBOeeb9gujK9XIQd6BDTOXnlK6yBoR91atzCSUzjPDhOr+NqsLRHSvz439uwkFRJQ7cqucGhvGfjoRPep6140IJbRzOCI8h5yUnTkxVyEd5ep4L7qNC+P9y+cgYzNrf2OjxUYI4sYj4qt2uBiLem/N6KV57gnKhl10/Iv9AOY8fG8d4ML6AAAAAElFTkSuQmCC';
  static const _paymentTermsBytes =
      'iVBORw0KGgoAAAANSUhEUgAAABQAAAAUCAYAAACNiR0NAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAFJSURBVDhPxVShUgMxEI1EMHMVZPJeTsQiEQhEBRLJJyCRlUj+AByyElGJwVVWVlQgkZWVSJjNJJ3c3l0np3gzO5fsZt++zO3GGGNM0zQzkr9TDMBWcnuw1oLkvay99w86fgpCrH3i/Cn3AD7LvUAKaRM/yYU+26sCYJ39OqbhnOvfSCcpwmWx7pj4JxEC2OmYBoBXkhsAL0enTsqEJYbUpfUlySfv/RXJQwjhrIpQg+QewDXJlXRJItxHrjFCkushS7GO0vSNrRchFbLVKASwBPBVEo9Ct81Q0ohv45y7LX0RNQpJvllrzxPxnORWWkgXiRhTqNWS/M59KsoGyQQ1CjNEVfrDFzp2RKFwUZo+JxicFI1M2LbtzSmTM5MIa/B/hPIay+DLnuSzXDGEMAPwKPMK4E7iVYQk39P3ULRIZ9QAxEeZ5IdKN3818JxjJyjgSQAAAABJRU5ErkJggg==';
  static const _creditDaysBytes =
      'iVBORw0KGgoAAAANSUhEUgAAABQAAAAUCAYAAACNiR0NAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAACaSURBVDhP7ZTRDYAgDETdgt62buIIjuAIjuAoGgwl5aiGBP0w8SX94MIdGFuG4dOIyMJaBMAOYGW9IG4KIYxaSdusppUCF9Y4s+Bugxegl3iMKjB9RlcVgb1UN+zlDzynYhaR6a5iMxcmQxXYgtcazZPiwSadddab8YyeljFdn0+2U8BmXleoOf4Au7aBrF0CYLLPkVdX7+OrHLZSY5AzJvwSAAAAAElFTkSuQmCC';
  static const _creditLimitBytes =
      'iVBORw0KGgoAAAANSUhEUgAAABQAAAAUCAYAAACNiR0NAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAADASURBVDhP1ZPNDcIwDIW7QbjZvjEKozACIzACGzAKo3SEjgAyiiP/JCkJXPgkS/GL/ZK67bL8FUT0nIjV+7zhTUS8eX0PMQ4iIt6NOEDV0AiDcD8AXI3wbQTDkkzQNASAoz5VN/VoGjIAcJIoBTt0DWcBgHNJRg39Cwn9QeigDXjmWVuNR/WUBrrOr4noYQpFbEXNRNb824ZL8WCVcQhvogmP/SnZ/CJrrZvCEeTG/K3mcXC++boh9ChSSge//zNe6q6HNbt6BngAAAAASUVORK5CYII=';
  static const _currencyBytes =
      'iVBORw0KGgoAAAANSUhEUgAAABQAAAAUCAYAAACNiR0NAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAFUSURBVDhPlVRtccMwDC2D9E9OT/mTQRiEQRiDjUHLYINQBg2DjcEgFEIhFEJ3Lyf5FDkf7bvzydaXJVnybvckAPyo6h3AKcueAp2QNk2zF5Fv7kXkhSvrboLO6EhVb5kf6UNQ1cHoUUTeZuQX0jlZAYW81VeUzUUF4Jb1CoLBmSmq6nvk572fczlccOXKhSbP6F1EPp0GeZVJUQ7nv6joTgGMfFLXBcBspg7ZV8F4fIgMtkuOpnIUQQO/jRTAh8tU9eDOyPeHM9kY/QSsG9MEwDrS6Mqoaejp8ewTYvW+eJNXyKl0XffFS2wyqmmwmi9Pit8Uw7coYr+xzqU9chAVQk2oeOB+MYKt6XCIyGC9OPR9v48yTzPyiMU6Rqx9TwB+4zn27yY4gpnHljJZ3S5rsPYpkXKuY934A60+yhysnpzfyetaY9cfwiOgg7ZtX/0cpyTjH/ZEhabB3MwUAAAAAElFTkSuQmCC';
  static const _branchNameBytes =
      'iVBORw0KGgoAAAANSUhEUgAAABQAAAAUCAYAAACNiR0NAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAACdSURBVDhPrZDBDYMwFEPZIL1ZzqkjMEJH6AjdnBE6QisiUoWA5ZTkSf+Ajf2/Mk0NAHiQ/NT6X4QQbmsJyXepb1pbeVFiAwDuZwsTrSWKGOO8dSyprP6hm3zhiBlduNTHXn6CQy4LB8Mgc9IwyJw0DDInDYPMScMgc9IwyJw0DDK3Cnl2huE0R/JZGldnt+X30UHqAfCqN/XMsOsyX82gpnk8XWU9AAAAAElFTkSuQmCC';
  static const _accountNumberBytes =
      'iVBORw0KGgoAAAANSUhEUgAAABQAAAAUCAYAAACNiR0NAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAC4SURBVDhPpdLLDcIwEATQdODcvLsXUwIdUQp0RgmU4FKCjDTIDP5npEjZsf0US9m2TlQ1isiN+6Wo6pE9kdenAojmNZQx6udQxirzGMqHO10bLR1spYumDWZ2T+8hhH0En0K9949TqJldce0VNO39K/N3oLxWSloXkReXsYa2vhS34v6TWRQY9z9poc65Pe+xT1WfyyhmXvfeXzAXU0NLWPpDvgdbKaE8D2MIo1k/jyGMnsIQoD3sDVDhg57BYTAlAAAAAElFTkSuQmCC';
  static const _swiftCodeBytes =
      'iVBORw0KGgoAAAANSUhEUgAAABQAAAAUCAYAAACNiR0NAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAADYSURBVDhP1ZPRDcIwDES7Qfmzz1+MwAiMwAZlBDaATRgBNmAURmAEkFEdzFFVNCofPCmqfK4vjtM2zV8A4AbgPnWxT8GTInKYutinMLpbDTWGIrJkrRCG/dHXnM/EeFh/IwxFZBuadwBgk/O9Prrhk1wA4DKkedy27WKo5oNIqmoXmncYMY8kxy+XBBdwXlXPXOyxma2yVuCXmdxVEKOpws38b2JNVU9Z+xoAO78QANdszl1PIo4dN+6mZtb5Zma25/erCGP/ImY19edPTH3GnKtGVY+szcIDKM5hZFA6yHcAAAAASUVORK5CYII=';
  static const _bankCountryBytes =
      'iVBORw0KGgoAAAANSUhEUgAAABQAAAAUCAYAAACNiR0NAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAENSURBVDhPvZTBEYJADEXtAC+Q/7lgCZZgB5agJViKHUAnlmAJlmAJOmEIE8OyoAffDLNLSD5JyLLZ/IuiKLYkHyLSATjF519B8qmriBxItsO+E5Fd9M1C8hVtkSHrvPCckNozzx7RNiIi51+uqDOivYo2nxnJm67eL5uhAqAPyjma4GIPlTWCwyi9ALR6zfW3Z0lQg5um2S61ZyQn6AOs3Lqu97YneZmIzgnGfpVluff3CoDrhyFXhs2i3QPoT1GKSZYp/Nv1GNoIWXBVVUfrL8m7j02iX3NYkz8Irc7aYC/LYploLzXARifhd0vZJ2gptrcPl2KVmLHGeY3PB670cxytr8U8Ggzg7kfJ8wYDA18Nc+mkYQAAAABJRU5ErkJggg==';

  String get _bytes => switch (asset) {
    'assets/icons/USA.png' => _usaBytes,
    'assets/icons/Year of Establish.png' => _yearBytes,
    'assets/icons/Payment Terms.png' => _paymentTermsBytes,
    'assets/icons/Credit Days.png' => _creditDaysBytes,
    'assets/icons/Credit Limit.png' => _creditLimitBytes,
    'assets/icons/Currency.png' => _currencyBytes,
    'assets/icons/Branch Name.png' => _branchNameBytes,
    'assets/icons/Account Number.png' => _accountNumberBytes,
    'assets/icons/SWIFT Code.png' => _swiftCodeBytes,
    'assets/icons/Bank Country.png' => _bankCountryBytes,
    'assets/icons/Bank Account Currency.png' => _currencyBytes,
    _ => _yearBytes,
  };

  @override
  Widget build(BuildContext context) => Container(
    width: 40,
    height: 40,
    alignment: Alignment.center,
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      color: Color(0x14191919),
    ),
    child: Image.memory(
      base64Decode(_bytes),
      width: 20,
      height: 20,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => const SizedBox(width: 20, height: 20),
    ),
  );
}

BoxDecoration _sectionDecoration() => BoxDecoration(
  color: Colors.white,
  borderRadius: BorderRadius.circular(8),
  boxShadow: const [
    BoxShadow(color: Color(0x14000000), blurRadius: 4, offset: Offset(0, 1)),
  ],
);
