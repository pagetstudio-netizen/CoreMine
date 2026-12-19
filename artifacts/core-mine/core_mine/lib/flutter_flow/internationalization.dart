import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../custom_code/country_runtime.dart';

const _kLocaleStorageKey = '__locale_key__';

class FFLocalizations {
  FFLocalizations(this.locale);

  final Locale locale;

  static FFLocalizations of(BuildContext context) =>
      Localizations.of<FFLocalizations>(context, FFLocalizations)!;

  static List<String> languages() => ['fr', 'en'];

  static late SharedPreferences _prefs;
  static Future initialize() async =>
      _prefs = await SharedPreferences.getInstance();
  static Future storeLocale(String locale) =>
      _prefs.setString(_kLocaleStorageKey, locale);
  static Locale? getStoredLocale() {
    final locale = _prefs.getString(_kLocaleStorageKey);
    return locale != null && locale.isNotEmpty ? createLocale(locale) : null;
  }

  String get languageCode => locale.toString();
  String? get languageShortCode =>
      _languagesWithShortCode.contains(locale.toString())
          ? '${locale.toString()}_short'
          : null;
  int get languageIndex => languages().contains(languageCode)
      ? languages().indexOf(languageCode)
      : 0;

  String getText(String key) => CountryRuntime.replaceCurrency(
        (kTranslationsMap[key] ?? {})[locale.toString()] ?? '',
      );

  String getVariableText({
    String? frText = '',
    String? enText = '',
  }) =>
      CountryRuntime.replaceCurrency([frText, enText][languageIndex] ?? '');

  static const Set<String> _languagesWithShortCode = {
    'ar',
    'az',
    'ca',
    'cs',
    'da',
    'de',
    'dv',
    'en',
    'es',
    'et',
    'fi',
    'fr',
    'gr',
    'he',
    'hi',
    'hu',
    'it',
    'km',
    'ku',
    'mn',
    'ms',
    'no',
    'pt',
    'ro',
    'ru',
    'rw',
    'sv',
    'th',
    'uk',
    'vi',
  };
}

/// Used if the locale is not supported by GlobalMaterialLocalizations.
class FallbackMaterialLocalizationDelegate
    extends LocalizationsDelegate<MaterialLocalizations> {
  const FallbackMaterialLocalizationDelegate();

  @override
  bool isSupported(Locale locale) => _isSupportedLocale(locale);

  @override
  Future<MaterialLocalizations> load(Locale locale) async =>
      SynchronousFuture<MaterialLocalizations>(
        const DefaultMaterialLocalizations(),
      );

  @override
  bool shouldReload(FallbackMaterialLocalizationDelegate old) => false;
}

/// Used if the locale is not supported by GlobalCupertinoLocalizations.
class FallbackCupertinoLocalizationDelegate
    extends LocalizationsDelegate<CupertinoLocalizations> {
  const FallbackCupertinoLocalizationDelegate();

  @override
  bool isSupported(Locale locale) => _isSupportedLocale(locale);

  @override
  Future<CupertinoLocalizations> load(Locale locale) =>
      SynchronousFuture<CupertinoLocalizations>(
        const DefaultCupertinoLocalizations(),
      );

  @override
  bool shouldReload(FallbackCupertinoLocalizationDelegate old) => false;
}

class FFLocalizationsDelegate extends LocalizationsDelegate<FFLocalizations> {
  const FFLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => _isSupportedLocale(locale);

  @override
  Future<FFLocalizations> load(Locale locale) =>
      SynchronousFuture<FFLocalizations>(FFLocalizations(locale));

  @override
  bool shouldReload(FFLocalizationsDelegate old) => false;
}

Locale createLocale(String language) => language.contains('_')
    ? Locale.fromSubtags(
        languageCode: language.split('_').first,
        scriptCode: language.split('_').last,
      )
    : Locale(language);

bool _isSupportedLocale(Locale locale) {
  final language = locale.toString();
  return FFLocalizations.languages().contains(
    language.endsWith('_')
        ? language.substring(0, language.length - 1)
        : language,
  );
}

final kTranslationsMap = <Map<String, Map<String, String>>>[
  // register
  {
    'feur6nuv': {
      'fr': 'Entrer votre adresse e-mail',
      'en': 'Enter your email address',
    },
    'dt7fay7o': {
      'fr': 'Entrer votre numéro whatsapp',
      'en': 'Enter your WhatsApp number',
    },
    '0b23rr9j': {
      'fr': 'Définir un mot de passe de connexion',
      'en': 'Set a login password',
    },
    '9z9x9ug5': {
      'fr': 'Confirmer le mot de passe de connexion',
      'en': 'Confirm login password',
    },
    '03qlg9b0': {
      'fr': 'Code de parrainage (facultatif)',
      'en': 'Referral code (optional)',
    },
    'w22aqcri': {
      'fr': 'Entrer le code de vérification',
      'en': 'Enter the verification code',
    },
    'vrl16b01': {
      'fr': 'Hello World',
      'en': 'Hello World',
    },
    'wwyrpen1': {
      'fr': 'Terminé',
      'en': 'Finished',
    },
    '8197z73g': {
      'fr': 'Utiliser un compte existant pour ',
      'en': 'Use an existing account to',
    },
    '1pd5umli': {
      'fr': 'se connecter',
      'en': 'log in',
    },
    'l1jt7ld9': {
      'fr': 'Utiliser un compte existant pour se connecter',
      'en': 'Use an existing account to log in',
    },
    'nelsjgiu': {
      'fr': 'Home',
      'en': 'Home',
    },
  },
  // login
  {
    'vh75labb': {
      'fr': 'Numéro WhatsApp',
      'en': 'WhatsApp number',
    },
    'v0tygi9p': {
      'fr': 'Entrer votre numéro WhatsApp',
      'en': 'Enter your WhatsApp number',
    },
    '4ti57jg6': {
      'fr': 'Mot de passe de connexion',
      'en': 'Login password',
    },
    'da8v0fjv': {
      'fr': 'Définir un mot de passe de connexion',
      'en': 'Set a login password',
    },
    'm7n5j2m4': {
      'fr': 'Mot de passe oublié?',
      'en': 'Forgot your password?',
    },
    '8hdb1z9w': {
      'fr': 'Connexion',
      'en': 'Login',
    },
    '1tyz4azx': {
      'fr': 'S\'inscrire',
      'en': 'Register',
    },
    'x86n5h57': {
      'fr': 'Télécharger l\'application ',
      'en': 'Download the app',
    },
    '97ob9fu3': {
      'fr': 'Home',
      'en': 'Home',
    },
  },
  // home
  {
    'mbcov4zb': {
      'fr': 'Recharger',
      'en': 'Recharge',
    },
    '2ooegv9w': {
      'fr': 'Équipe',
      'en': 'Team',
    },
    'v7k74m13': {
      'fr': 'Service client',
      'en': 'Customer service',
    },
    'rxrpe20n': {
      'fr': 'Inviter',
      'en': 'Invite',
    },
    'mp5y91e8': {
      'fr': 'Se connecter',
      'en': 'Log in',
    },
    '8pxd0rgl': {
      'fr': 'Loterie',
      'en': 'Lottery',
    },
    '8b1jx0be': {
      'fr': ' PDF ',
      'en': 'PDF',
    },
    'i83vxz5g': {
      'fr': 'Tutoriel',
      'en': 'Tutorial',
    },
    'o29dekop': {
      'fr': 'Retrait',
      'en': 'Withdrawal',
    },
    '6oel9ik4': {
      'fr': 'Échanger',
      'en': 'To exchange',
    },
    '9iih7j86': {
      'fr': 'Paramètres',
      'en': 'Settings',
    },
    'jpezihe3': {
      'fr': 'Télécharger',
      'en': 'Download',
    },
    'qg3auqdz': {
      'fr': 'Gagner des pièces',
      'en': 'Earn coins',
    },
    '8iplyvsk': {
      'fr': 'Recevoir 5000 CFA',
      'en': 'Receive 5000 CFA',
    },
    'v2htvjjk': {
      'fr': 'Service client',
      'en': 'Customer service',
    },
    'qtqbkvxr': {
      'fr': 'Inviter',
      'en': 'Invite',
    },
    '86repf91': {
      'fr': 'Transaction P2P',
      'en': 'P2P Transaction',
    },
    'xyg74z5d': {
      'fr': 'Voir la commande',
      'en': 'View the order',
    },
    'dbdm4sr7': {
      'fr': 'Disponible pour \nretrait   ',
      'en': 'Available for\ncollection',
    },
    '8pczsmtn': {
      'fr': 'Mes recharge\n',
      'en': 'My top-ups',
    },
    'wc5i4jqh': {
      'fr': 'Mes retrait\n',
      'en': 'My withdrawals',
    },
    '3vpsxcyl': {
      'fr': 'Puissance de Hachage CoreMine',
      'en': 'CoreMine Hash Power',
    },
    'u1dftctn': {
      'fr': 'Montant d\'achat',
      'en': 'Purchase amount',
    },
    'ykabxf2w': {
      'fr': ' FCFA',
      'en': 'FCFA',
    },
    'c3zovxjy': {
      'fr': '3600 FCFA',
      'en': '3600 FCFA',
    },
    'gh1rxyjb': {
      'fr': 'Revenus',
      'en': 'Revenues',
    },
    'omr15ihc': {
      'fr': ' FCFA',
      'en': 'FCFA',
    },
    'iju4u1fd': {
      'fr': '456 FCFA',
      'en': '456 FCFA',
    },
    'fmhicbhi': {
      'fr': 'Période de revenus',
      'en': 'Income period',
    },
    'wszbzi8c': {
      'fr': 'Taux de Rendement',
      'en': 'Rate of Return',
    },
    'er8kc8jy': {
      'fr': 'Montant d\'achat:  ',
      'en': 'Purchase amount:',
    },
    'myi6fpji': {
      'fr': 'FCFA',
      'en': 'FCFA',
    },
    'nc7vibwc': {
      'fr': 'Hello World',
      'en': 'Hello World',
    },
    'xb4qyueq': {
      'fr': 'Achat',
      'en': 'Purchase',
    },
    'tyzjk9wu': {
      'fr': 'Accueil',
      'en': 'Welcome',
    },
    'i7d9512w': {
      'fr': 'P2P',
      'en': 'P2P',
    },
    'fos12grn': {
      'fr': 'Mineur',
      'en': 'Minor',
    },
    'az0116x8': {
      'fr': 'Communauté',
      'en': 'Community',
    },
    'b45s06t9': {
      'fr': 'Actifs',
      'en': 'Assets',
    },
    'y4rvhv8y': {
      'fr': 'Home',
      'en': 'Home',
    },
  },
  // p2p
  {
    '55ytvmcv': {
      'fr': 'Gagner des pièces',
      'en': 'Earn coins',
    },
    'jezcbiqx': {
      'fr': 'Finance simple',
      'en': 'Simple Finance',
    },
    '2dr7oxkx': {
      'fr': 'Déposez des fonds et obtenez automatiquent un rendement maximale',
      'en': 'Deposit funds and automatically receive maximum returns',
    },
    'ltqeecor': {
      'fr': 'Terme fixe',
      'en': 'Fixed term',
    },
    'x5rzu8um': {
      'fr': 'CFA',
      'en': 'CFA',
    },
    'ylelq87x': {
      'fr': 'Taux de rendement total',
      'en': 'Total rate of return',
    },
    '6iwur6ov': {
      'fr': ' jours',
      'en': 'days',
    },
    'hkhwjfdg': {
      'fr': '3 jours',
      'en': '3 days',
    },
    'ibeqbaqk': {
      'fr': 'Durée',
      'en': 'Duration',
    },
    'jyqgj7zv': {
      'fr': ' Dépôt ',
      'en': 'Deposit',
    },
    'gobjy8w2': {
      'fr': 'Mes actifs',
      'en': 'My assets',
    },
    't31jendx': {
      'fr': 'CFA',
      'en': 'CFA',
    },
    'onniov27': {
      'fr': 'Montant gélé',
      'en': 'Frozen amount',
    },
    'sncm8eib': {
      'fr': ' FCFA',
      'en': 'FCFA',
    },
    'tzq4bvxm': {
      'fr': '5000',
      'en': '5000',
    },
    'oca7cl7k': {
      'fr': 'Fonds de retour',
      'en': 'Return funds',
    },
    'ey6eq0v5': {
      'fr': ' FCFA',
      'en': 'FCFA',
    },
    '6frl52l1': {
      'fr': '5000',
      'en': '5000',
    },
    'xsm61wp0': {
      'fr': 'Cycle financier',
      'en': 'Financial cycle',
    },
    'cfckspqn': {
      'fr': 'Jours',
      'en': 'Days',
    },
    'iyvilfn4': {
      'fr': '5000',
      'en': '5000',
    },
    'f26pdojf': {
      'fr': 'Date de dépôt',
      'en': 'Filing date',
    },
    'ub7kny50': {
      'fr': '5000',
      'en': '5000',
    },
    'ypzj962x': {
      'fr': 'Remarque : Remboursement automatique à l\'échéance',
      'en': 'Note: Automatic repayment at maturity',
    },
    'thv0rpl8': {
      'fr': 'Pas plus',
      'en': 'No more',
    },
    'jw5gi75j': {
      'fr': 'Expiré',
      'en': 'Expired',
    },
    'v3z4od30': {
      'fr': 'Expiré',
      'en': 'Expired',
    },
    'uq1zhnh7': {
      'fr': 'CFA',
      'en': 'CFA',
    },
    '4ffut14v': {
      'fr': 'Montant gélé',
      'en': 'Frozen amount',
    },
    'wqdl9ylv': {
      'fr': ' FCFA',
      'en': 'FCFA',
    },
    'mscla43q': {
      'fr': '5000',
      'en': '5000',
    },
    'x9bol3le': {
      'fr': 'Fonds de retour',
      'en': 'Return funds',
    },
    '6sdgz6i0': {
      'fr': ' FCFA',
      'en': 'FCFA',
    },
    '0aanbk1j': {
      'fr': '5000',
      'en': '5000',
    },
    'uv5qffmn': {
      'fr': 'Cycle financier',
      'en': 'Financial cycle',
    },
    '4flggwnx': {
      'fr': 'Jours',
      'en': 'Days',
    },
    '6aq3blqr': {
      'fr': '5000',
      'en': '5000',
    },
    'tdc6y8z7': {
      'fr': 'Terminé le',
      'en': 'Finished',
    },
    'ov653nj1': {
      'fr': '5000',
      'en': '5000',
    },
    'j4dm0tq0': {
      'fr': 'Remarque : Le remboursement à été crédité sur votre compte',
      'en': 'Note: The refund has been credited to your account.',
    },
    '4ou11bol': {
      'fr': 'Accueil',
      'en': 'Welcome',
    },
    '4dnwrrls': {
      'fr': 'P2P',
      'en': 'P2P',
    },
    'gncb9okj': {
      'fr': 'Mineur',
      'en': 'Minor',
    },
    '5qh4ojcp': {
      'fr': 'Communauté',
      'en': 'Community',
    },
    'qfxqnom4': {
      'fr': 'Actifs',
      'en': 'Assets',
    },
    '887yszvn': {
      'fr': 'Home',
      'en': 'Home',
    },
  },
  // p2pdetails
  {
    '7tl06pup': {
      'fr': 'Gagner des pièces',
      'en': 'Earn coins',
    },
    '12x2vaf0': {
      'fr': 'Finance simple',
      'en': 'Simple Finance',
    },
    'k5atxk5i': {
      'fr': 'Déposez des fonds et obtenez automatiquent un rendement maximale',
      'en': 'Deposit funds and automatically receive maximum returns',
    },
    'yebl0ki9': {
      'fr': 'Nom du produit',
      'en': 'Product Name',
    },
    'ddduza6g': {
      'fr': 'Choisissez la devise',
      'en': 'Choose the currency',
    },
    'v8oc0brm': {
      'fr': 'CFA',
      'en': 'CFA',
    },
    'da0rx1qa': {
      'fr': 'FCFA',
      'en': 'FCFA',
    },
    'wi4setqf': {
      'fr': 'Solde du portefeuille',
      'en': 'Portfolio balance',
    },
    '0bgwubzg': {
      'fr': 'CFA',
      'en': 'CFA',
    },
    '94poy8t2': {
      'fr': 'FCFA',
      'en': 'FCFA',
    },
    '51gcmqil': {
      'fr': 'FCFA',
      'en': 'FCFA',
    },
    'o0qcoti8': {
      'fr': 'Veuillez entrer le montant',
      'en': 'Please enter the amount',
    },
    '3jcp6bt3': {
      'fr': 'Tout',
      'en': 'All',
    },
    'c6qp7u1q': {
      'fr': 'FCFA',
      'en': 'FCFA',
    },
    'kv3y4ttg': {
      'fr': 'Cycle financier',
      'en': 'Financial cycle',
    },
    'p1tgnval': {
      'fr': 'Jours',
      'en': 'Days',
    },
    'k8p6nl7f': {
      'fr': '3Jours',
      'en': '3 Days',
    },
    '8mcf6m96': {
      'fr': 'Taux de rendement total',
      'en': 'Total rate of return',
    },
    'owz3dkyl': {
      'fr': 'Revenu sur ',
      'en': 'Returned to',
    },
    'jtc58gaq': {
      'fr': ' jours',
      'en': 'days',
    },
    's1zggaql': {
      'fr': 'Revenu sur 3 jours',
      'en': '3-day income',
    },
    '70qanitl': {
      'fr': ' FCFA',
      'en': 'FCFA',
    },
    '5n4xn0m9': {
      'fr': '104%',
      'en': '104%',
    },
    'hulbnwrd': {
      'fr': ' Confirmer le dépôt ',
      'en': 'Confirm the deposit',
    },
    '3k995214': {
      'fr': 'Home',
      'en': 'Home',
    },
  },
  // confirm_achat
  {
    't8e5efb7': {
      'fr': 'CoreMine HashPower',
      'en': 'CoreMine HashPower',
    },
    '0c0yxski': {
      'fr':
          'Fermes de minage entièrement conformes aux normes d\'énergie verte à travers les États-Unis, avec une disponibilité de 99,9 %',
      'en':
          'Mining farms fully compliant with green energy standards across the United States, with 99.9% availability',
    },
    'y76lpgaz': {
      'fr': 'Produit',
      'en': 'Product',
    },
    'skubq4wb': {
      'fr': 'Montant du produit',
      'en': 'Product amount',
    },
    'qj51edmf': {
      'fr': 'FCFA',
      'en': 'FCFA',
    },
    'u8eipk2e': {
      'fr': '5000FCFA',
      'en': '500 FCFA',
    },
    'jaetro6v': {
      'fr': 'Gains',
      'en': 'Earnings',
    },
    'gkbm84la': {
      'fr': ' FCFA',
      'en': 'FCFA',
    },
    'azld94de': {
      'fr': '450',
      'en': '450',
    },
    'xjs4j8fd': {
      'fr': 'Période de Gains',
      'en': 'Earnings Period',
    },
    'fj16dw89': {
      'fr': 'Gains Total',
      'en': 'Total Earnings',
    },
    'fnusj3w4': {
      'fr': ' FCFA',
      'en': 'FCFA',
    },
    's4ne6k3m': {
      'fr': '450',
      'en': '450',
    },
    'xmpxl8dx': {
      'fr': 'Taux de rendement',
      'en': 'Rate of return',
    },
    '1pqm5piu': {
      'fr': 'Solde disponible',
      'en': 'Available balance',
    },
    '0pzrtpe2': {
      'fr': 'CFA',
      'en': 'CFA',
    },
    '0qflt0cs': {
      'fr': 'FCFA',
      'en': 'FCFA',
    },
    'qwsc0o0p': {
      'fr': 'FCFA',
      'en': 'FCFA',
    },
    'mf7bzl0t': {
      'fr': 'Confirmé l\'achat',
      'en': 'Purchase confirmed',
    },
    'lghsp981': {
      'fr': 'Home',
      'en': 'Home',
    },
  },
  // miner
  {
    '2wc8rc2d': {
      'fr': 'Niveau CM',
      'en': 'CM level',
    },
    'rx0753tp': {
      'fr': 'CM',
      'en': 'CM',
    },
    '5pu9vwh1': {
      'fr': 'CM',
      'en': 'CM',
    },
    'lfex4s7j': {
      'fr': 'Revenu HasPower cumulé',
      'en': 'Cumulative HasPower revenue',
    },
    'e7g99bs9': {
      'fr': '+',
      'en': '+',
    },
    '0ye010hd': {
      'fr': 'FCFA',
      'en': 'FCFA',
    },
    '0vuq31vq': {
      'fr': 'Revenus HasPower ',
      'en': 'HasPower Revenue',
    },
    '2kj6zh8b': {
      'fr': 'Valeur de mes machines',
      'en': 'Value of my machines',
    },
    'xik6r52w': {
      'fr': 'FCFA',
      'en': 'FCFA',
    },
    'tlcfqotu': {
      'fr': 'Revenus HasPower ',
      'en': 'HasPower Revenue',
    },
    'rldv3h0w': {
      'fr': 'Ma puissance de calcul',
      'en': 'My computing power',
    },
    '9bwj3p1d': {
      'fr': 'Montant d\'achat',
      'en': 'Purchase amount',
    },
    'b22wgbss': {
      'fr': ' FCFA',
      'en': 'FCFA',
    },
    'gf6zokvv': {
      'fr': '3600 FCFA',
      'en': '3600 FCFA',
    },
    '7q8v0n9c': {
      'fr': 'Revenus',
      'en': 'Revenues',
    },
    'pmnrntgw': {
      'fr': ' FCFA',
      'en': 'FCFA',
    },
    'no9hgwcs': {
      'fr': '456 FCFA',
      'en': '456 FCFA',
    },
    'onn5w7mi': {
      'fr': 'Expire dans',
      'en': 'Expires in',
    },
    'eu4e24qr': {
      'fr': ' Jours',
      'en': 'Days',
    },
    'lc47lzdy': {
      'fr': 'Taux de Rendement',
      'en': 'Rate of Return',
    },
    '54biqb3x': {
      'fr': 'Valeur:  ',
      'en': 'Value:',
    },
    'e565iz4j': {
      'fr': 'FCFA',
      'en': 'FCFA',
    },
    's4pmf7wm': {
      'fr': 'Hello World',
      'en': 'Hello World',
    },
    'q9jj5gd2': {
      'fr': 'Recevoir',
      'en': 'Receive',
    },
    '8eli1bur': {
      'fr': 'Pas plus',
      'en': 'No more',
    },
    'owpcv27c': {
      'fr': 'Accueil',
      'en': 'Welcome',
    },
    'ruedhv7m': {
      'fr': 'P2P',
      'en': 'P2P',
    },
    '012jq7i9': {
      'fr': 'Mineur',
      'en': 'Minor',
    },
    '9aj8vwet': {
      'fr': 'Communauté',
      'en': 'Community',
    },
    'q0856xra': {
      'fr': 'Actifs',
      'en': 'Assets',
    },
    '9nx55klk': {
      'fr': 'Home',
      'en': 'Home',
    },
  },
  // communaute
  {
    '5gh3pi13': {
      'fr': 'Communauté',
      'en': 'Community',
    },
    '9b9kcca4': {
      'fr':
          'Les partenaires se rassemblent pour le lancement officiel du projet P2P renforcé de CoreMine ',
      'en':
          'The partners gather for the official launch of CoreMine\'s enhanced P2P project',
    },
    'qbn57t0t': {
      'fr': ' 2026/09/20 ',
      'en': '2026/09/20',
    },
    'y3yakmt7': {
      'fr': '2536',
      'en': '2536',
    },
    's4b0ipgt': {
      'fr': '2536',
      'en': '2536',
    },
    'bwdiyrxm': {
      'fr':
          'Session de Partage Physique de CoreMine | Main dans la Main avec l\'Équipe Ukrainienne pour Co-construire le Plan de Développement Régional ',
      'en':
          'CoreMine Physical Sharing Session | Hand in Hand with the Ukrainian Team to Co-create the Regional Development Plan',
    },
    'txzi1a7j': {
      'fr': ' 2026/09/14',
      'en': '2026/09/14',
    },
    '65fhrce7': {
      'fr': '4457',
      'en': '4457',
    },
    '0t4qypqa': {
      'fr': '1762',
      'en': '1762',
    },
    'rrdm9t8l': {
      'fr':
          'Le roadshow physique de CoreMine s\'est déroulé avec succès, unissant les forces pour bâtir un avenir de valeur durable à long terme. ',
      'en':
          'CoreMine\'s physical roadshow was a success, uniting forces to build a sustainable, long-term future of value.',
    },
    'fr0kr03w': {
      'fr': ' 2026/09/09',
      'en': '2026/09/09',
    },
    'aqd9a7u3': {
      'fr': '5423',
      'en': '5423',
    },
    '9zas51kb': {
      'fr': '1616',
      'en': '1616',
    },
    '7a0rsaf9': {
      'fr':
          'Le tout nouveau siège de CoreMine à Singapour est officiellement inauguré. ',
      'en':
          'CoreMine\'s brand new headquarters in Singapore is officially opened.',
    },
    '3dvq4ed0': {
      'fr': ' 2026/09/08',
      'en': '2026/09/08',
    },
    'xhtc9do1': {
      'fr': '9290',
      'en': '9290',
    },
    '4k6sspbt': {
      'fr': '1941',
      'en': '1941',
    },
    'caegiwys': {
      'fr': 'Plus de contenu',
      'en': 'More content',
    },
    '6o6q62a3': {
      'fr': 'Présentention',
      'en': 'Presentation',
    },
    'egpnjaqy': {
      'fr': 'CoreMine',
      'en': 'CoreMine',
    },
    '41qncbxh': {
      'fr':
          'Le premier écosystème mondial de puissance de calcul Hash pour les cryptomonnaies ',
      'en':
          'The world\'s first hash computing power ecosystem for cryptocurrencies',
    },
    'bl44sm9i': {
      'fr':
          'CoreMine est un groupe innovant spécialisé dans les actifs numériques, dont le siège est situé aux États-Unis. Dans un cadre d\'exploitation strictement conforme aux réglementations, la plateforme se positionne comme une « Marketplace P2P et fournisseur de services de puissance de calcul Hash ». ',
      'en':
          'CoreMine is an innovative group specializing in digital assets, headquartered in the United States. Operating within a framework strictly compliant with regulations, the platform positions itself as a \"P2P Marketplace and Hash Computing Power Service Provider\".',
    },
    'cet3bqqk': {
      'fr':
          'Au sein de l\'écosystème CoreMine, l\'intégralité des fonds investis par les utilisateurs est consacrée à la location et à la maintenance de véritables équipements de minage ainsi qu\'à l\'acquisition de puissance de calcul blockchain réelle à l\'échelle mondiale. Les revenus principaux des utilisateurs proviennent exclusivement de la production réelle de puissance de calcul et des services à valeur ajoutée du marché P2P. Le système exclusif de progression des niveaux CM permet à chaque participant de générer des revenus tout en développant ses compétences en matière de négociation d\'actifs numériques et sa réputation, conformément aux exigences réglementaires internationales. ',
      'en':
          'Within the CoreMine ecosystem, all user investment is dedicated to leasing and maintaining real mining equipment and acquiring real blockchain computing power globally. Users\' primary revenue comes exclusively from the actual production of computing power and value-added services within the P2P marketplace. The exclusive CM level progression system allows each participant to generate income while developing their digital asset trading skills and reputation, in accordance with international regulatory requirements.',
    },
    '2b7y4kai': {
      'fr': 'Dans l\'écosystème CoreMine, ',
      'en': 'Within the CoreMine ecosystem,',
    },
    'vl8tkpdh': {
      'fr': 'Le règlement des produits comprend deux parties : ',
      'en': 'The product regulations comprise two parts:',
    },
    'kellnf0f': {
      'fr': '1. Revenus de base de la puissance de calcul : ',
      'en': '1. Basic income from computing power:',
    },
    'hmn05y5u': {
      'fr':
          'Calculés selon les ressources de calcul attribuées, la durée de fonctionnement et les règles de règlement du produit.',
      'en':
          'Calculated according to the allocated computing resources, the operating time and the product\'s settlement rules.',
    },
    'rgkh61io': {
      'fr':
          'CoreMine est un groupe innovant spécialisé dans les actifs numériques, dont le siège est situé aux États-Unis. Dans un cadre d\'exploitation strictement conforme aux réglementations, la plateforme se positionne comme une « Marketplace P2P et fournisseur de services de puissance de calcul Hash ». ',
      'en':
          'CoreMine is an innovative group specializing in digital assets, headquartered in the United States. Operating within a framework strictly compliant with regulations, the platform positions itself as a \"P2P Marketplace and Hash Computing Power Service Provider\".',
    },
    'v6ia7a6e': {
      'fr': '2. Récompenses opérationnelles du niveau CM : ',
      'en': '2. Operational rewards at the CM level:',
    },
    'a6fdhjel': {
      'fr':
          'Distribuées selon le niveau CM actuel de l\'utilisateur, les résultats des évaluations et les règles promotionnelles de la plateforme.',
      'en':
          'Distributed according to the user\'s current CM level, evaluation results, and the platform\'s promotional rules.',
    },
    '8odi0jtw': {
      'fr':
          'CoreMine est un groupe innovant spécialisé dans les actifs numériques, dont le siège est situé aux États-Unis. Dans un cadre d\'exploitation strictement conforme aux réglementations, la plateforme se positionne comme une « Marketplace P2P et fournisseur de services de puissance de calcul Hash ». ',
      'en':
          'CoreMine is an innovative group specializing in digital assets, headquartered in the United States. Operating within a framework strictly compliant with regulations, the platform positions itself as a \"P2P Marketplace and Hash Computing Power Service Provider\".',
    },
    'lkl623iq': {
      'fr':
          'Les revenus de base de la puissance de calcul et les récompenses du niveau CM sont enregistrés séparément. Les utilisateurs peuvent consulter dans leur compte la durée du produit, les montants réglés, la source des récompenses et l\'historique détaillé. ',
      'en':
          'Compute power base income and CM-level rewards are recorded separately. Users can view the product duration, payment amounts, reward source, and detailed history in their account.',
    },
    'y2ollym5': {
      'fr': 'Équipe dirigeante de CoreMine ',
      'en': 'CoreMine Management Team',
    },
    'fd7i01oa': {
      'fr':
          'Le développement rapide de CoreMine repose sur une équipe de direction et de technologie de premier plan, composée d\'experts issus de la Silicon Valley, de Wall Street et des plus grands pools de minage mondiaux. ',
      'en':
          'CoreMine\'s rapid development is based on a leading management and technology team comprised of experts from Silicon Valley, Wall Street, and the world\'s largest mining pools.',
    },
    'sefmxdhe': {
      'fr': 'Fondateur et Directeur Général — Marcus Vance ',
      'en': 'Founder and CEO — Marcus Vance',
    },
    'h742ev29': {
      'fr':
          'Diplômé en informatique de l\'Université Stanford, ancien trader quantitatif à Wall Street et pionnier des nœuds complets Bitcoin. Marcus possède plus de dix ans d\'expérience dans la gestion d\'actifs numériques et s\'engage à transformer la liquidité des actifs traditionnels grâce à la technologie financière et à des modèles commerciaux innovants. ',
      'en':
          'A Stanford University computer science graduate, former Wall Street quantitative trader, and pioneer of Bitcoin full nodes, Marcus has over ten years of experience in digital asset management and is committed to transforming the liquidity of traditional assets through financial technology and innovative business models.',
    },
    '800jxnl5': {
      'fr': 'Directeur Technique — Dr. Alan Sterling ',
      'en': 'Technical Director — Dr. Alan Sterling',
    },
    '86d6iovu': {
      'fr':
          'Ancien architecte de systèmes distribués dans une grande entreprise technologique de la Silicon Valley et docteur en cryptographie. Le Dr Sterling a personnellement conçu le moteur intelligent de mise en relation P2P et le réseau haute performance de gestion de la puissance de calcul de CoreMine, garantissant une réponse en quelques millisecondes et une sécurité maximale des actifs. ',
      'en':
          'A former distributed systems architect at a major Silicon Valley technology company and a PhD in cryptography, Dr. Sterling personally designed CoreMine\'s intelligent P2P matching engine and high-performance computing power management network, ensuring millisecond response times and maximum asset security.',
    },
    'hz49ua75': {
      'fr': 'Directrice de la Gestion des Risques — Sarah Jenkins',
      'en': 'Director of Risk Management — Sarah Jenkins',
    },
    'f8thenud': {
      'fr':
          'Ancienne vice-présidente principale du département de lutte contre le blanchiment d\'argent (AML) d\'une banque américaine conforme à la réglementation. Sarah a conçu un système complet de prévention de la fraude ainsi qu\'un mécanisme rigoureux d\'évaluation des niveaux CM, établissant une solide base juridique et financière pour la plateforme. ',
      'en':
          'Formerly Senior Vice President of the Anti-Money Laundering (AML) department at a US-regulated bank, Sarah designed a comprehensive fraud prevention system and a rigorous CM level assessment mechanism, establishing a solid legal and financial foundation for the platform.',
    },
    '4xqp3sfo': {
      'fr': 'Les principaux avantages de CoreMine ',
      'en': 'The main advantages of CoreMine',
    },
    'pjycg4ko': {
      'fr': ' 1. Une véritable puissance de calcul physique ',
      'en': '1. True physical computing power',
    },
    'm77aixzy': {
      'fr':
          ' 100 % soutenue par de véritables équipements de minage et des centres d\'énergie verte à faible coût. Les revenus proviennent du minage réel sur blockchain et non de bulles spéculatives numériques. ',
      'en':
          '100% backed by real mining equipment and low-cost green energy centers. Revenue comes from actual blockchain mining, not speculative digital bubbles.',
    },
    '2kzt0vux': {
      'fr':
          'CoreMine est un groupe innovant spécialisé dans les actifs numériques, dont le siège est situé aux États-Unis. Dans un cadre d\'exploitation strictement conforme aux réglementations, la plateforme se positionne comme une « Marketplace P2P et fournisseur de services de puissance de calcul Hash ». ',
      'en':
          'CoreMine is an innovative group specializing in digital assets, headquartered in the United States. Operating within a framework strictly compliant with regulations, the platform positions itself as a \"P2P Marketplace and Hash Computing Power Service Provider\".',
    },
    'ff12mphk': {
      'fr': ' 2. Un modèle innovant de double liquidité ',
      'en': '2. An innovative dual liquidity model',
    },
    'ia960ep3': {
      'fr':
          'CoreMine est le pionnier du modèle « Revenus de puissance de calcul + Transfert libre P2P ». Les utilisateurs perçoivent des revenus quotidiens tout en pouvant mettre leurs produits en vente à tout moment sur le marché P2P, vendre directement à des acheteurs internationaux et récupérer leur capital en toute sécurité. ',
      'en':
          'CoreMine pioneered the \"Computing Power Revenue + Free P2P Transfer\" model. Users earn daily income while being able to list their products for sale at any time on the P2P marketplace, sell directly to international buyers, and securely withdraw their capital.',
    },
    '7c6wkmn0': {
      'fr':
          'CoreMine est un groupe innovant spécialisé dans les actifs numériques, dont le siège est situé aux États-Unis. Dans un cadre d\'exploitation strictement conforme aux réglementations, la plateforme se positionne comme une « Marketplace P2P et fournisseur de services de puissance de calcul Hash ». ',
      'en':
          'CoreMine is an innovative group specializing in digital assets, headquartered in the United States. Operating within a framework strictly compliant with regulations, the platform positions itself as a \"P2P Marketplace and Hash Computing Power Service Provider\".',
    },
    'mrq6qzcu': {
      'fr': ' 3. Un système de sécurité renforcé (Progression des niveaux CM) ',
      'en': '3. A reinforced security system (Progression of CM levels)',
    },
    'jzgcc4y0': {
      'fr':
          ' La plateforme applique un système obligatoire de progression par niveaux et interdit toute montée directe vers les niveaux supérieurs par simple investissement financier. Cette approche favorise la stabilité de l\'écosystème et sélectionne des utilisateurs de confiance. ',
      'en':
          'The platform employs a mandatory level-based progression system and prohibits direct advancement to higher levels through financial investment alone. This approach fosters ecosystem stability and selects trustworthy users.',
    },
    'qtb55n8t': {
      'fr':
          'CoreMine est un groupe innovant spécialisé dans les actifs numériques, dont le siège est situé aux États-Unis. Dans un cadre d\'exploitation strictement conforme aux réglementations, la plateforme se positionne comme une « Marketplace P2P et fournisseur de services de puissance de calcul Hash ». ',
      'en':
          'CoreMine is an innovative group specializing in digital assets, headquartered in the United States. Operating within a framework strictly compliant with regulations, the platform positions itself as a \"P2P Marketplace and Hash Computing Power Service Provider\".',
    },
    'c03yqca3': {
      'fr': ' 4. Subventions complètes de stockage ',
      'en': '4. Comprehensive storage subsidies',
    },
    'ut1kdkfq': {
      'fr':
          ' Des subventions hebdomadaires exclusives de 3000 à 60000 FCFA sont accordées selon le niveau CM afin d\'encourager la progression des utilisateurs et de compenser efficacement les fluctuations du marché. ',
      'en':
          'Exclusive weekly subsidies of 3000 to 60000 FCFA are granted according to CM level in order to encourage user progress and effectively compensate for market fluctuations.',
    },
    'rkpzregf': {
      'fr':
          'CoreMine est un groupe innovant spécialisé dans les actifs numériques, dont le siège est situé aux États-Unis. Dans un cadre d\'exploitation strictement conforme aux réglementations, la plateforme se positionne comme une « Marketplace P2P et fournisseur de services de puissance de calcul Hash ». ',
      'en':
          'CoreMine is an innovative group specializing in digital assets, headquartered in the United States. Operating within a framework strictly compliant with regulations, the platform positions itself as a \"P2P Marketplace and Hash Computing Power Service Provider\".',
    },
    'nr3ynap4': {
      'fr': 'HashPower Plan ',
      'en': 'HashPower Plan',
    },
    'll1x5nzj': {
      'fr':
          'HashPower Plan est le produit phare de CoreMine destiné aux utilisateurs et aux passionnés de puissance de calcul du monde entier. En louant des unités de puissance de calcul soigneusement réparties, les utilisateurs bénéficient de revenus de minage de cryptomonnaies stables et compétitifs. \nAfin de garantir la stabilité de l\'écosystème et la rétention des capitaux à long terme, les utilisateurs qui progressent régulièrement du niveau CM1 au niveau CM5 bénéficient de taux de rendement nettement supérieurs pour un même produit HashPower Plan. Le tableau suivant présente les rendements statiques et les périodes d\'amortissement correspondants à chaque niveau CM. ',
      'en':
          'HashPower Plan is CoreMine\'s flagship product for users and computing power enthusiasts worldwide. By leasing carefully allocated computing power units, users benefit from stable and competitive cryptocurrency mining revenues. To ensure ecosystem stability and long-term capital retention, users who consistently progress from CM1 to CM5 receive significantly higher returns on the same HashPower Plan. The following table shows the static returns and payback periods for each CM level.',
    },
    'tr6lxa4h': {
      'fr': 'Méthode de calcul du produit ',
      'en': 'Product calculation method',
    },
    'lfxw6y4v': {
      'fr': 'Tous les produits utilisent la même formule de calcul : ',
      'en': 'All products use the same calculation formula:',
    },
    '60acwgqz': {
      'fr':
          'Revenu du cycle = Valeur du produit ÷ Jours de récupération de référence × Durée du cycle \nTaux de rendement du cycle = Revenu du cycle ÷ Valeur du produit × 100 % \nRevenu quotidien moyen = Revenu du cycle ÷ Durée du cycle ',
      'en':
          'Cycle Revenue = Product Value ÷ Reference Recovery Days × Cycle Length\nCycle Yield Rate = Cycle Revenue ÷ Product Value × 100%\nAverage Daily Revenue = Cycle Revenue ÷ Cycle Length',
    },
    'qwc5aohp': {
      'fr':
          'CoreMine est un groupe innovant spécialisé dans les actifs numériques, dont le siège est situé aux États-Unis. Dans un cadre d\'exploitation strictement conforme aux réglementations, la plateforme se positionne comme une « Marketplace P2P et fournisseur de services de puissance de calcul Hash ». ',
      'en':
          'CoreMine is an innovative group specializing in digital assets, headquartered in the United States. Operating within a framework strictly compliant with regulations, the platform positions itself as a \"P2P Marketplace and Hash Computing Power Service Provider\".',
    },
    'hf5ovxqy': {
      'fr':
          'La période d\'amortissement statique est une estimation mathématique basée sur les règles actuelles du produit. Elle ne prend pas en compte les écarts de prix du marché P2P, les frais, les promotions ni les fluctuations du marché. ',
      'en':
          'The static amortization period is a mathematical estimate based on the product\'s current rules. It does not take into account P2P market price differences, fees, promotions, or market fluctuations.',
    },
    'ytw418tu': {
      'fr':
          'CoreMine est un groupe innovant spécialisé dans les actifs numériques, dont le siège est situé aux États-Unis. Dans un cadre d\'exploitation strictement conforme aux réglementations, la plateforme se positionne comme une « Marketplace P2P et fournisseur de services de puissance de calcul Hash ». ',
      'en':
          'CoreMine is an innovative group specializing in digital assets, headquartered in the United States. Operating within a framework strictly compliant with regulations, the platform positions itself as a \"P2P Marketplace and Hash Computing Power Service Provider\".',
    },
    'icc45k1s': {
      'fr':
          'Système de commissions d’équipe : Invitez des amis, gagnez en réputation et en avantages ',
      'en': 'Team commission system: Invite friends, earn reputation and perks',
    },
    'cjam1wv0': {
      'fr':
          'En plus de profiter des revenus statiques importants générés par la puissance de calcul, les utilisateurs peuvent également débloquer des revenus passifs grâce au développement d’une équipe. Plus votre niveau CM est élevé, plus votre taux de commission devient avantageux : ',
      'en':
          'In addition to benefiting from the significant static revenue generated by computing power, users can also unlock passive income by building a team. The higher your CM level, the more advantageous your commission rate becomes.',
    },
    'nzw89pm0': {
      'fr': 'Niveau de promotion Lv1',
      'en': 'Promotion level Lv1',
    },
    'axvdftqf': {
      'fr':
          ' En recommandant avec succès des amis pour acheter des contrats de puissance de calcul, vous pouvez recevoir 20 % des revenus quotidiens de minage des amis directement recommandés comme récompense de promotion.',
      'en':
          'By successfully referring friends to purchase computing power contracts, you can receive 20% of the daily mining revenue of the directly referred friends as a promotion reward.',
    },
    'yk7u6pye': {
      'fr':
          'CoreMine est un groupe innovant spécialisé dans les actifs numériques, dont le siège est situé aux États-Unis. Dans un cadre d\'exploitation strictement conforme aux réglementations, la plateforme se positionne comme une « Marketplace P2P et fournisseur de services de puissance de calcul Hash ». ',
      'en':
          'CoreMine is an innovative group specializing in digital assets, headquartered in the United States. Operating within a framework strictly compliant with regulations, the platform positions itself as a \"P2P Marketplace and Hash Computing Power Service Provider\".',
    },
    'ev6f3mx5': {
      'fr': 'Exemple de calcul des revenus ',
      'en': 'Example of income calculation',
    },
    'b2a2los8': {
      'fr': 'Exemple 1 :',
      'en': 'Example 1:',
    },
    'iwzbnpzr': {
      'fr':
          '• Revenus quotidiens de minage de l’ami directement recommandé : 55 000 FCFA ',
      'en':
          '• Daily mining income from directly recommended friend: 55,000 FCFA',
    },
    'ehpb10lw': {
      'fr': '• Votre commission : 55000 FCFA × 20 % = 11000 FCFA ',
      'en': '• Your commission: 55,000 FCFA × 20% = 11,000 FCFA',
    },
    'nvfugvih': {
      'fr': 'Exemple 2 :',
      'en': 'Example 2:',
    },
    'v43qnbv7': {
      'fr':
          '• Revenus quotidiens de minage de l’ami directement recommandé : 200 000 FCFA ',
      'en':
          '• Daily mining income from directly recommended friend: 200,000 FCFA',
    },
    'bkki607l': {
      'fr': '• Votre commission : 200000 FCFA × 20 % = 40000 FCFA ',
      'en': '• Your commission: 200,000 FCFA × 20% = 40,000 FCFA',
    },
    'tan7z34p': {
      'fr': 'Mineur',
      'en': 'Minor',
    },
    '3rrjertu': {
      'fr': 'Plan de puissance de calcul HashPower  ',
      'en': 'HashPower Computing Power Plan',
    },
    '7yv3jwa1': {
      'fr':
          'La plateforme propose son produit phare — HashPower Plan — aux utilisateurs du monde entier et aux passionnés de puissance de calcul. Les utilisateurs peuvent louer des packs de puissance de hachage précisément divisés et profiter de revenus stables et compétitifs issus du minage de cryptomonnaies. \nAfin d’assurer la stabilité de l’écosystème et la conservation des capitaux à long terme, lorsque les utilisateurs augmentent progressivement leur niveau CM sous le système de contrôle des risques de la plateforme (de CM1 à CM5), le rendement de production du même produit de puissance de calcul augmente considérablement aux niveaux CM supérieurs. Voici la matrice détaillée de production statique et de période de récupération du HashPower Plan correspondant à chaque niveau CM : ',
      'en':
          'The platform offers its flagship product—HashPower Plan—to users worldwide and computing power enthusiasts. Users can rent precisely divided hash power packages and benefit from stable and competitive income from cryptocurrency mining.\nTo ensure ecosystem stability and long-term capital preservation, as users progressively increase their CM level under the platform\'s risk management system (from CM1 to CM5), the production yield of the same computing power product increases significantly at higher CM levels. Here is the detailed static production and payback period matrix for the HashPower Plan corresponding to each CM level:',
    },
    '1zl94ec2': {
      'fr': 'Méthode de calcul du produit ',
      'en': 'Product calculation method',
    },
    'o1to8lh3': {
      'fr':
          'Tous les produits de chaque niveau utilisent la même formule de calcul statique : ',
      'en':
          'All products at each level use the same static calculation formula:',
    },
    'zc0k2slz': {
      'fr':
          'Production de période = montant du produit ÷ jours de récupération de référence du niveau × période du produit ',
      'en':
          'Period production = product amount ÷ level reference recovery days × product period',
    },
    'cp97tuwj': {
      'fr':
          'Taux de rendement de période = production de période ÷ montant du produit × 100 % ',
      'en':
          'Period rate of return = period production ÷ amount of product × 100%',
    },
    'csvgqqho': {
      'fr':
          'Production quotidienne moyenne = production de période ÷ période du produit ',
      'en': 'Average daily production = period production ÷ product period',
    },
    '7h6wl9cd': {
      'fr':
          ' La période de récupération statique est une estimation mathématique calculée selon un fonctionnement continu basé sur les règles actuelles du produit et n’inclut pas les écarts de prix des transactions P2P, les frais, les changements d’activité ou les fluctuations du marché. ',
      'en':
          'The static payback period is a mathematical estimate calculated under continuous operation based on current product rules and does not include P2P transaction price variances, fees, business changes or market fluctuations.',
    },
    'xe32tceu': {
      'fr': 'Equipe',
      'en': 'Team',
    },
    'gxdsr27v': {
      'fr':
          'Système de commissions d’équipe : Invitez des amis, gagnez en réputation et en avantages ',
      'en': 'Team commission system: Invite friends, earn reputation and perks',
    },
    'gjp87gt9': {
      'fr':
          'En plus de profiter des revenus statiques importants générés par la puissance de calcul, les utilisateurs peuvent également débloquer des revenus passifs grâce au développement d’une équipe. Plus votre niveau CM est élevé, plus votre taux de commission devient avantageux : ',
      'en':
          'In addition to benefiting from the significant static revenue generated by computing power, users can also unlock passive income by building a team. The higher your CM level, the more advantageous your commission rate becomes.',
    },
    '3djpmp3r': {
      'fr': 'Niveau de promotion Lv1',
      'en': 'Promotion level Lv1',
    },
    '5aarsqq9': {
      'fr':
          'En recommandant avec succès des amis pour acheter des contrats de puissance de calcul, vous pouvez recevoir 20 % des revenus quotidiens de minage des amis directement recommandés comme récompense de promotion.',
      'en':
          'By successfully referring friends to purchase computing power contracts, you can receive 20% of the daily mining revenue of the directly referred friends as a promotion reward.',
    },
    'su0ldx91': {
      'fr':
          'CoreMine est un groupe innovant spécialisé dans les actifs numériques, dont le siège est situé aux États-Unis. Dans un cadre d\'exploitation strictement conforme aux réglementations, la plateforme se positionne comme une « Marketplace P2P et fournisseur de services de puissance de calcul Hash ». ',
      'en':
          'CoreMine is an innovative group specializing in digital assets, headquartered in the United States. Operating within a framework strictly compliant with regulations, the platform positions itself as a \"P2P Marketplace and Hash Computing Power Service Provider\".',
    },
    'y1zq62w8': {
      'fr': 'Exemple de calcul des revenus ',
      'en': 'Example of income calculation',
    },
    'lu62asbu': {
      'fr': 'Exemple 1 :',
      'en': 'Example 1:',
    },
    'ob3f6yu4': {
      'fr':
          '• Revenus quotidiens de minage de l’ami directement recommandé : 55 000 FCFA ',
      'en':
          '• Daily mining income from directly recommended friend: 55,000 FCFA',
    },
    'g42ym12s': {
      'fr': '• Votre commission : 55000 FCFA × 20 % = 11000 FCFA ',
      'en': '• Your commission: 55,000 FCFA × 20% = 11,000 FCFA',
    },
    'neefr1nc': {
      'fr': 'Exemple 2 :',
      'en': 'Example 2:',
    },
    'ot43fql3': {
      'fr':
          '• Revenus quotidiens de minage de l’ami directement recommandé : 200 000 FCFA ',
      'en':
          '• Daily mining income from directly recommended friend: 200,000 FCFA',
    },
    '63tmirb3': {
      'fr': '• Votre commission : 200000 FCFA × 20 % = 40000 FCFA ',
      'en': '• Your commission: 200,000 FCFA × 20% = 40,000 FCFA',
    },
    'us5bf1qp': {
      'fr': 'Passez à l\'Équipe ',
      'en': 'Switch to Team',
    },
    'cgmxvpm6': {
      'fr': 'Lv1 ',
      'en': 'Level 1',
    },
    '1knmvbuy': {
      'fr': 'pour Obtenir des Avantages',
      'en': 'To Obtain Benefits',
    },
    'slimy0mk': {
      'fr': 'Niveau de promotion Lv1',
      'en': 'Promotion level Lv1',
    },
    'aeavqj6u': {
      'fr': 'Obtenir des Récompenses de Parrainage ',
      'en': 'Earn Referral Rewards',
    },
    'qaz7qh6v': {
      'fr': 'Lv1=20%',
      'en': 'Level 1 = 20%',
    },
    'nkzesgxo': {
      'fr': 'Exemple de calcul des revenus ',
      'en': 'Example of income calculation',
    },
    'pvhegpu5': {
      'fr': 'Récompense de Commission',
      'en': 'Commission Reward',
    },
    '8xj1rmlt': {
      'fr': 'Personnes',
      'en': 'People',
    },
    'v1fgcuou': {
      'fr': '• Lv1',
      'en': '• Level 1',
    },
    '0lvub67c': {
      'fr': 'Exemple : Votre filleul direct (',
      'en': 'Example: Your direct godson (',
    },
    'v41phl8y': {
      'fr': 'Lv1',
      'en': 'Level 1',
    },
    'fkuml51g': {
      'fr': ') achète ',
      'en': ') bought',
    },
    'gq267itf': {
      'fr': 'HashPower Plan No.6. ',
      'en': 'HashPower Plan No. 6.',
    },
    'h0iynywn': {
      'fr': 'Si son revenu quotidien est de ',
      'en': 'If his daily income is',
    },
    '8sww3a52': {
      'fr': '3000.00 FCFA',
      'en': '3000.00 FCFA',
    },
    'dgybekqv': {
      'fr': ', vous recevrez une commission quotidienne de ',
      'en': 'You will receive a daily commission of',
    },
    'w5x2vf8s': {
      'fr': '3000 × 20% = 600 FCFA.',
      'en': '3000 × 20% = 600 FCFA.',
    },
    'nmt4nk4b': {
      'fr': 'Hello World',
      'en': 'Hello World',
    },
    'a42uu8da': {
      'fr': 'Accueil',
      'en': 'Welcome',
    },
    '2lbxgmsb': {
      'fr': 'P2P',
      'en': 'P2P',
    },
    'rum74pt1': {
      'fr': 'Mineur',
      'en': 'Minor',
    },
    '9yiykvzw': {
      'fr': 'Communauté',
      'en': 'Community',
    },
    'j8gz2wti': {
      'fr': 'Actifs',
      'en': 'Assets',
    },
    'c7200q3o': {
      'fr': 'Home',
      'en': 'Home',
    },
  },
  // actifs
  {
    'hsy7knw7': {
      'fr': 'ID ',
      'en': 'ID',
    },
    'usobkfu3': {
      'fr': 'Actifs totaux ',
      'en': 'Total assets',
    },
    '0s3o2skk': {
      'fr': 'FCFA',
      'en': 'FCFA',
    },
    '2k42ayzl': {
      'fr': '******',
      'en': '******',
    },
    'ix0clken': {
      'fr': 'Revenu d\'aujourd\'hui ',
      'en': 'Returned today',
    },
    'fwdgt3sm': {
      'fr': ' FCFA',
      'en': 'FCFA',
    },
    'xo1yk0nv': {
      'fr': 'Recharger',
      'en': 'Recharge',
    },
    'd200g1r7': {
      'fr': 'Retrait',
      'en': 'Withdrawal',
    },
    'axvc2wpo': {
      'fr': 'Gagner des pièces',
      'en': 'Earn coins',
    },
    'fy6agg7x': {
      'fr': 'Historique des actifs',
      'en': 'Asset History',
    },
    'swfkvylv': {
      'fr': 'Niveau CM',
      'en': 'CM level',
    },
    'f9sv6k02': {
      'fr': 'CM ',
      'en': 'CM',
    },
    'bj3brmxd': {
      'fr': 'CM 0',
      'en': 'CM 0',
    },
    'vh5f11s7': {
      'fr': 'Nom Promu',
      'en': 'Promoted Name',
    },
    'hn1gsmwz': {
      'fr': 'Promu',
      'en': 'Promoted',
    },
    'bhgqgj84': {
      'fr': 'Valeur des Machines de Minage ≥  ',
      'en': 'Mining Machine Value ≥',
    },
    'qkofgq56': {
      'fr': '/9000 FCFA',
      'en': '/9000 FCFA',
    },
    'o1973sn8': {
      'fr': 'Hello World',
      'en': 'Hello World',
    },
    'jg6hpou3': {
      'fr': 'Évaluation de Progression',
      'en': 'Progress Assessment',
    },
    'hrmw51fx': {
      'fr': 'Aperçu des Données CoreMine ',
      'en': 'CoreMine Data Overview',
    },
    '7h6o9iqu': {
      'fr': ' FCFA',
      'en': 'FCFA',
    },
    'l7wafra2': {
      'fr': '0',
      'en': '0',
    },
    '4akbgton': {
      'fr': 'Revenu total de Hachage',
      'en': 'Total Hash Revenue',
    },
    'i4z9fozj': {
      'fr': ' FCFA',
      'en': 'FCFA',
    },
    'qtoldc3m': {
      'fr': '0',
      'en': '0',
    },
    'iwm9dd7v': {
      'fr': ' Ma Puissance de Hachage',
      'en': 'My Chopping Power',
    },
    'kup3dsbu': {
      'fr': ' FCFA',
      'en': 'FCFA',
    },
    'eygp0tml': {
      'fr': '0',
      'en': '0',
    },
    'qfqodc0g': {
      'fr': 'Revenu de Minage auto',
      'en': 'Auto Mining Income',
    },
    'u1l6h4vj': {
      'fr': ' FCFA',
      'en': 'FCFA',
    },
    'homuhghz': {
      'fr': '0',
      'en': '0',
    },
    'o5ugut25': {
      'fr': ' Valeur Totale des Machines de Minage ',
      'en': 'Total Value of Mining Machines',
    },
    'k1zknxlm': {
      'fr': '0',
      'en': '0',
    },
    'xy0qodqs': {
      'fr': 'Taille de l\'équipe',
      'en': 'Team size',
    },
    'z38np9v9': {
      'fr': ' FCFA',
      'en': 'FCFA',
    },
    'aswy52kw': {
      'fr': '0',
      'en': '0',
    },
    'evhctrf7': {
      'fr': 'Revenu de l\'équipe',
      'en': 'Returned from the team',
    },
    'fnwg9xp3': {
      'fr': ' FCFA',
      'en': 'FCFA',
    },
    'kqfxu6zy': {
      'fr': '0',
      'en': '0',
    },
    'ytoth94w': {
      'fr': 'Total Revenu cumulé',
      'en': 'Total Cumulative Income',
    },
    '8kaw1xfv': {
      'fr': ' FCFA',
      'en': 'FCFA',
    },
    '77s2kr0f': {
      'fr': '0',
      'en': '0',
    },
    'rz3qz0bx': {
      'fr': ' Valeur Totale des Retraits',
      'en': 'Total Value of Withdrawals',
    },
    'm12hi4ov': {
      'fr': 'Accueil',
      'en': 'Welcome',
    },
    'hsn566yd': {
      'fr': 'P2P',
      'en': 'P2P',
    },
    'zh0icmtd': {
      'fr': 'Mineur',
      'en': 'Minor',
    },
    '0k0q9vu7': {
      'fr': 'Communauté',
      'en': 'Community',
    },
    'zjt3s6hi': {
      'fr': 'Actifs',
      'en': 'Assets',
    },
    '6368uky8': {
      'fr': 'Home',
      'en': 'Home',
    },
  },
  // recharge
  {
    'g2oclz6b': {
      'fr': '3600',
      'en': '3600',
    },
    'lt9ucz03': {
      'fr': 'FCFA',
      'en': 'FCFA',
    },
    'twefancl': {
      'fr': 'Veuillez saisir le montant de la recharge...',
      'en': 'Please enter the top-up amount...',
    },
    'i3wnhj1u': {
      'fr': '16500',
      'en': '16500',
    },
    'shpyykif': {
      'fr': '35000',
      'en': '35000',
    },
    's691e1uy': {
      'fr': '80000',
      'en': '80000',
    },
    '33m7bclj': {
      'fr': '160000',
      'en': '160000',
    },
    'rho0vv8z': {
      'fr': 'Veillez choisir une méthode de paiement pour votre recharge.',
      'en': 'Please choose a payment method for your top-up.',
    },
    'acntnum1': {
      'fr': 'Numéro du compte utilisé pour le dépôt',
      'en': 'Account number used for the deposit',
    },
    'acntnum2': {
      'fr': 'Saisis le numéro du compte de paiement',
      'en': 'Enter the payment account number',
    },
    'acntnum3': {
      'fr': 'Saisis un numéro de compte valide (6 à 40 caractères).',
      'en': 'Enter a valid account number (6 to 40 characters).',
    },
    'acntnum4': {
      'fr': 'Ce numéro aidera à vérifier ton dépôt.',
      'en': 'This number helps us verify your deposit.',
    },
    'mrw6pdsu': {
      'fr': 'FCFA',
      'en': 'FCFA',
    },
    'kgze67bw': {
      'fr': 'Recharge minimale',
      'en': 'Minimum charge',
    },
    'ot6teuiz': {
      'fr': 'FCFA 3000',
      'en': 'FCFA 3000',
    },
    'ljknng3b': {
      'fr': 'Recharge maximale direct',
      'en': 'Maximum direct charging',
    },
    'mqe5xi7a': {
      'fr': 'FCFA 500 000',
      'en': 'FCFA 500,000',
    },
    'jzkp4asz': {
      'fr': 'Notez que les actifs sont convertis telque suite: \n1\$ = 600CFA',
      'en': 'Note that the assets are converted as follows:\n\$1 = 600 CFA',
    },
    'obmi7dzd': {
      'fr': 'Recharge',
      'en': 'Recharge',
    },
    'txsaf330': {
      'fr': 'Home',
      'en': 'Home',
    },
  },
  // mtn
  {
    '7jh0hneq': {
      'fr': 'No Commande:',
      'en': 'Order Number:',
    },
    'g9r6ajk8': {
      'fr': 'copie',
      'en': 'copy',
    },
    'vzqloyao': {
      'fr': 'Montant:',
      'en': 'Amount:',
    },
    'wyj83god': {
      'fr': 'copie',
      'en': 'copy',
    },
    'krxttqos': {
      'fr': 'Type de compte:',
      'en': 'Account type:',
    },
    'bhh4g6dz': {
      'fr': 'Marchant MTN',
      'en': 'MTN Merchant',
    },
    'fdjz2n1n': {
      'fr': 'copie',
      'en': 'copy',
    },
    'p0rrcao7': {
      'fr': 'Nom du compte:',
      'en': 'Account name:',
    },
    'kg9tjt00': {
      'fr': 'LUCIEN MONEY',
      'en': 'LUCIEN MONEY',
    },
    'sxeml4i5': {
      'fr': 'copie',
      'en': 'copy',
    },
    'tpxv9s78': {
      'fr': 'Numéro de compte:',
      'en': 'Account number:',
    },
    '5yppqxdo': {
      'fr': '650066212',
      'en': '650066212',
    },
    't812e7ah': {
      'fr': 'copie',
      'en': 'copy',
    },
    'ttxlg0z7': {
      'fr': 'Montant',
      'en': 'Amount',
    },
    'ew56sqeb': {
      'fr': '*',
      'en': '*',
    },
    'ionh4g8e': {
      'fr': 'Montant*',
      'en': 'Amount*',
    },
    'wqo75h5a': {
      'fr': 'Veillez  saisir le montant de votre transaction',
      'en': 'Please enter the amount of your transaction.',
    },
    'l0jx64st': {
      'fr':
          'Après avoir effectuer la transaction veillez patientez 10 minutes et vous le recevrez dans votre compte.',
      'en':
          'After completing the transaction, please wait 10 minutes and you will receive it in your account.',
    },
    'epi4izbt': {
      'fr': 'Terminé',
      'en': 'Finished',
    },
    'sz3gchwz': {
      'fr': 'Home',
      'en': 'Home',
    },
  },
  // orange
  {
    'w25ge5jh': {
      'fr': 'No Commande:',
      'en': 'Order Number:',
    },
    '5ff0i37t': {
      'fr': 'copie',
      'en': 'copy',
    },
    'lh405hed': {
      'fr': 'Montant:',
      'en': 'Amount:',
    },
    'fslyjkoq': {
      'fr': 'copie',
      'en': 'copy',
    },
    'xmu8d4ln': {
      'fr': 'Type de compte:',
      'en': 'Account type:',
    },
    't1za23tb': {
      'fr': 'Marchant Orange',
      'en': 'Orange Merchant',
    },
    'tan074s9': {
      'fr': 'copie',
      'en': 'copy',
    },
    '2x6pysvh': {
      'fr': 'Nom du compte:',
      'en': 'Account name:',
    },
    '0746al13': {
      'fr': 'NADINE',
      'en': 'NADINE',
    },
    '4ood62av': {
      'fr': 'copie',
      'en': 'copy',
    },
    '68icbp2z': {
      'fr': 'Numéro de compte:',
      'en': 'Account number:',
    },
    '1x4cyqew': {
      'fr': 'copie',
      'en': 'copy',
    },
    '2bhu3gax': {
      'fr': 'Montant',
      'en': 'Amount',
    },
    'm3ox022b': {
      'fr': '*',
      'en': '*',
    },
    '8bdrcpde': {
      'fr': 'Montant*',
      'en': 'Amount*',
    },
    '36hi3cm7': {
      'fr': 'Veillez  saisir le montant de votre transaction',
      'en': 'Please enter the amount of your transaction.',
    },
    '30621s1d': {
      'fr':
          'Après avoir effectuer la transaction veillez patientez 10 minutes et vous le recevrez dans votre compte.',
      'en':
          'After completing the transaction, please wait 10 minutes and you will receive it in your account.',
    },
    'zuqvvx5x': {
      'fr': 'Terminé',
      'en': 'Finished',
    },
    'm1d8d083': {
      'fr': 'Home',
      'en': 'Home',
    },
  },
  // usdt
  {
    'jaghezc3': {
      'fr': 'Portefeuille électronique',
      'en': 'Electronic wallet',
    },
    'hf990h3x': {
      'fr':
          'Veuillez ouvrir votre  portefeuille electronique puis envoyer la somme à l\'adresse de paiement ci-dessous. il est à noter que :',
      'en':
          'Please open your e-wallet and send the amount to the payment address below. Please note that:',
    },
    'px6ofw8c': {
      'fr': ' 1  USD = 600 CFA',
      'en': '1 USD = 600 CFA',
    },
    'mkde382x': {
      'fr':
          'Veuillez ouvrir votre  portefeuille electronique puis envoyer la somme à l\'adresse de paiement ci-dessous',
      'en':
          'Please open your e-wallet and then send the amount to the payment address below.',
    },
    '8bbwzmhj': {
      'fr': 'Le montant que vous devez payer est : ',
      'en': 'The amount you need to pay is:',
    },
    '088t1gt3': {
      'fr': 'Le montant que vous devez payer est :',
      'en': 'The amount you need to pay is:',
    },
    'm8eomonk': {
      'fr': '0x392a1da7b8436822e8eb58fbd9aedbc09cd60bf6',
      'en': '0x392a1da7b8436822e8eb58fbd9aedbc09cd60bf6',
    },
    '6qqohvf4': {
      'fr': 'Recharge vers',
      'en': 'Recharge towards',
    },
    'qy30favl': {
      'fr': 'Solde du compte',
      'en': 'Account balance',
    },
    'xpghcvx9': {
      'fr': 'Minimum de recharge',
      'en': 'Minimum charge',
    },
    'ahwvbn1q': {
      'fr': '10.00 USDT',
      'en': '10.00 USDT',
    },
    'u0a2egsi': {
      'fr': 'Frais de traitement',
      'en': 'Processing fees',
    },
    'ibvnoyut': {
      'fr': '0.00 USDT',
      'en': '0.00 USDT',
    },
    'a73rw2hg': {
      'fr': 'Arrivée prévue dans',
      'en': 'Arrival expected in',
    },
    '61urdqb6': {
      'fr': '5 minutes',
      'en': '5 minutes',
    },
    'r76x3tqr': {
      'fr': 'Terminé',
      'en': 'Finished',
    },
    'xipnp2hl': {
      'fr': 'Home',
      'en': 'Home',
    },
  },
  // historique
  {
    'ewplfzhq': {
      'fr': 'Historique des actifs',
      'en': 'Asset History',
    },
    'cp17plna': {
      'fr': 'Tout',
      'en': 'All',
    },
    'm7orn7ug': {
      'fr': 'Heure',
      'en': 'Hour',
    },
    '0ew44bzm': {
      'fr': 'Type',
      'en': 'Kind',
    },
    '1pjr8sn4': {
      'fr': 'Montant',
      'en': 'Amount',
    },
    'i2s7e90y': {
      'fr': 'Statut',
      'en': 'Status',
    },
    'dzxaz28w': {
      'fr': 'Recharge',
      'en': 'Recharge',
    },
    'a0m0r5y8': {
      'fr': ' CFA',
      'en': 'CFA',
    },
    'tqzzk87c': {
      'fr': '5000 CFA',
      'en': '5000 CFA',
    },
    'w6jpie1h': {
      'fr': 'Traitement',
      'en': 'Treatment',
    },
    '9epy19sr': {
      'fr': 'Terminé',
      'en': 'Finished',
    },
    'r4esn13m': {
      'fr': 'Rejeté',
      'en': 'Rejected',
    },
    '46q3zaay': {
      'fr': 'Retrait',
      'en': 'Withdrawal',
    },
    'gx1hfa7b': {
      'fr': ' CFA',
      'en': 'CFA',
    },
    'mvoy7ed6': {
      'fr': '5000 CFA',
      'en': '5000 CFA',
    },
    '1ihu5n8a': {
      'fr': 'Traitement',
      'en': 'Treatment',
    },
    'b57n11tk': {
      'fr': 'Terminé',
      'en': 'Finished',
    },
    'h889tels': {
      'fr': 'Rejeté',
      'en': 'Rejected',
    },
    'j8kphcvw': {
      'fr': 'Recharge',
      'en': 'Recharge',
    },
    'itouooci': {
      'fr': 'Heure',
      'en': 'Hour',
    },
    '1lovdb4k': {
      'fr': 'Type',
      'en': 'Kind',
    },
    '7dlh9041': {
      'fr': 'Montant',
      'en': 'Amount',
    },
    '6s2gzrl4': {
      'fr': 'Statut',
      'en': 'Status',
    },
    'cu9n9r7j': {
      'fr': 'Recharge',
      'en': 'Recharge',
    },
    '4dl7k1bn': {
      'fr': ' CFA',
      'en': 'CFA',
    },
    's7o6999u': {
      'fr': '5000 CFA',
      'en': '5000 CFA',
    },
    'cmk0egk4': {
      'fr': 'Traitement',
      'en': 'Treatment',
    },
    'f3o7xjbi': {
      'fr': 'Terminé',
      'en': 'Finished',
    },
    'ppq237yk': {
      'fr': 'Rejeté',
      'en': 'Rejected',
    },
    'oypvk36g': {
      'fr': 'Retrait',
      'en': 'Withdrawal',
    },
    '8mioozua': {
      'fr': 'Heure',
      'en': 'Hour',
    },
    'iplc30hu': {
      'fr': 'Type',
      'en': 'Kind',
    },
    'fmvs6tkl': {
      'fr': 'Montant',
      'en': 'Amount',
    },
    'h88y0gno': {
      'fr': 'Statut',
      'en': 'Status',
    },
    'vdx8ayz5': {
      'fr': 'Retrait',
      'en': 'Withdrawal',
    },
    'hkd60i8g': {
      'fr': ' CFA',
      'en': 'CFA',
    },
    'feofkpdj': {
      'fr': '5000 CFA',
      'en': '5000 CFA',
    },
    '0xcrbug4': {
      'fr': 'Traitement',
      'en': 'Treatment',
    },
    'r2h90bq2': {
      'fr': 'Terminé',
      'en': 'Finished',
    },
    'oidr2kj7': {
      'fr': 'Rejeté',
      'en': 'Rejected',
    },
    'jvb7kcud': {
      'fr': 'Home',
      'en': 'Home',
    },
  },
  // Retrait
  {
    '2x7ni9si': {
      'fr': 'Retrait',
      'en': 'Withdrawal',
    },
    'kdwg385q': {
      'fr': 'Monnaie de Retrait',
      'en': 'Withdrawal Currency',
    },
    '9zt00xyt': {
      'fr': 'CFA',
      'en': 'CFA',
    },
    'y6pvsbff': {
      'fr': 'FCFA',
      'en': 'FCFA',
    },
    'bu2h4ay0': {
      'fr': 'Réseau de Transfert',
      'en': 'Transfer Network',
    },
    'fmci2bmx': {
      'fr': 'Adresse de retrait',
      'en': 'Collection address',
    },
    '6d1bjil6': {
      'fr': 'Veuillez saisir une adresse de retrait valide...',
      'en': 'Please enter a valid pickup address...',
    },
    '5sjhu7dj': {
      'fr': 'Montant du Retrait',
      'en': 'Withdrawal Amount',
    },
    'd6jvouxw': {
      'fr': 'Veuillez entrer le montant',
      'en': 'Please enter the amount',
    },
    'e6swctzb': {
      'fr': 'Tout',
      'en': 'All',
    },
    'j50c9muj': {
      'fr': 'FCFA',
      'en': 'FCFA',
    },
    '7iwitc79': {
      'fr': 'Solde disponible:',
      'en': 'Available balance:',
    },
    'ub1w2yv5': {
      'fr': 'CFA',
      'en': 'CFA',
    },
    'pkrvioeu': {
      'fr': ' FCFA',
      'en': 'FCFA',
    },
    'wfz9lchr': {
      'fr': 'FCFA',
      'en': 'FCFA',
    },
    'uqy6p12t': {
      'fr': 'Frais de réseau',
      'en': 'Network charges',
    },
    'ufjr879o': {
      'fr': ' FCFA',
      'en': 'FCFA',
    },
    '4vpiqdgh': {
      'fr': 'Frais d\'entreprise',
      'en': 'Business expenses',
    },
    'nc79a42r': {
      'fr': '10%',
      'en': '10%',
    },
    '1qmmsbiv': {
      'fr': 'Montant réel à recevoir',
      'en': 'Actual amount to be received',
    },
    '5fz8ygwd': {
      'fr': ' FCFA',
      'en': 'FCFA',
    },
    '1pw46vu4': {
      'fr': 'Retrait',
      'en': 'Withdrawal',
    },
    'eiw3gydo': {
      'fr':
          '- Les retraits seront disponible uniquement les jours ouvrables du Lundi à Vendredi entre 8h00 et 16h00 heure d\'Afrique de l\'ouest.',
      'en':
          '- Withdrawals will only be available on weekdays from Monday to Friday between 8:00 a.m. and 4:00 p.m. West Africa Time.',
    },
    '2g0jzko7': {
      'fr':
          '- Il est conseillé d\'effectuer au moins un retrait par jour pour agrandir votre communauté.',
      'en':
          '- It is recommended to make at least one withdrawal per day to grow your community.',
    },
    '2tmbrqg4': {
      'fr':
          '- Le traitement de votre demande de retrait prendra moins de 6 heures pour que les fonds parviennent sur votre compte. En cas de retard, vous pouvez contacter le service client.',
      'en':
          'Your withdrawal request will be processed within 6 hours for the funds to reach your account. If there is a delay, you can contact customer service.',
    },
    'qprvmp7t': {
      'fr': 'Home',
      'en': 'Home',
    },
  },
  // service
  {
    'ku4513al': {
      'fr': 'Service client',
      'en': 'Customer service',
    },
    'sqd3ktf7': {
      'fr': 'Contactez-nous',
      'en': 'Contact us',
    },
    '9k4nxiui': {
      'fr':
          'Service 24/24 heures, si vous avez des questions, veuillez nous contacter !',
      'en': '24/7 service, if you have any questions, please contact us!',
    },
    '6itrw4w9': {
      'fr': 'Assistant Telegram',
      'en': 'Telegram Assistant',
    },
    'bp30ummm': {
      'fr': 'Groupe Telegram',
      'en': 'Telegram Group',
    },
    'h02w7fsf': {
      'fr': 'Receptioniste Whatsapp',
      'en': 'WhatsApp Receptionist',
    },
    'pd6wzc07': {
      'fr': 'Presentation de Promotion Hors Ligne',
      'en': 'Offline Promotion Presentation',
    },
    'ojxqkdlo': {
      'fr':
          'Les partenaires se rassemblent pour le lancement officiel du projet P2P renforcé de CoreMine ',
      'en':
          'The partners gather for the official launch of CoreMine\'s enhanced P2P project',
    },
    'fen4zlqp': {
      'fr': ' 2026/09/20 ',
      'en': '2026/09/20',
    },
    '2g33g20r': {
      'fr': '2536',
      'en': '2536',
    },
    'ygulu6vo': {
      'fr': '2536',
      'en': '2536',
    },
    'qgq66a6b': {
      'fr':
          'Session de Partage Physique de CoreMine | Main dans la Main avec l\'Équipe Ukrainienne pour Co-construire le Plan de Développement Régional ',
      'en':
          'CoreMine Physical Sharing Session | Hand in Hand with the Ukrainian Team to Co-create the Regional Development Plan',
    },
    'wp77rl2e': {
      'fr': ' 2026/09/14',
      'en': '2026/09/14',
    },
    'zu1mrv6g': {
      'fr': '4457',
      'en': '4457',
    },
    'ei3jizho': {
      'fr': '1762',
      'en': '1762',
    },
    'd0kxy522': {
      'fr':
          'Le roadshow physique de CoreMine s\'est déroulé avec succès, unissant les forces pour bâtir un avenir de valeur durable à long terme. ',
      'en':
          'CoreMine\'s physical roadshow was a success, uniting forces to build a sustainable, long-term future of value.',
    },
    'ik0cvyk1': {
      'fr': ' 2026/09/09',
      'en': '2026/09/09',
    },
    'u6bv5udy': {
      'fr': '5423',
      'en': '5423',
    },
    'fjc3d3vq': {
      'fr': '1616',
      'en': '1616',
    },
    'kibp18sc': {
      'fr':
          'Le tout nouveau siège de CoreMine à Singapour est officiellement inauguré. ',
      'en':
          'CoreMine\'s brand new headquarters in Singapore is officially opened.',
    },
    'kyguxkg0': {
      'fr': ' 2026/09/08',
      'en': '2026/09/08',
    },
    'bbv2wq09': {
      'fr': '9290',
      'en': '9290',
    },
    'wrrachcw': {
      'fr': '1941',
      'en': '1941',
    },
    'wtb5i1bd': {
      'fr': 'Home',
      'en': 'Home',
    },
  },
  // equipe
  {
    'dvtng8g9': {
      'fr': 'Service client',
      'en': 'Customer service',
    },
    'fzqktkld': {
      'fr': 'Inviter des amis',
      'en': 'Invite friends',
    },
    'hn9simqz': {
      'fr':
          'Partagez sur les réseaux sociaux, invitez vos amis à rejoindre et gagnez des récompenses de commission. ',
      'en':
          'Share on social media, invite your friends to join and earn commission rewards.',
    },
    'bggpl3xb': {
      'fr': 'Commission d\'invitation',
      'en': 'Invitation Committee',
    },
    '7i3ai9yg': {
      'fr': 'Récompenses cumulatives de commission',
      'en': 'Cumulative commission rewards',
    },
    'm4nlofut': {
      'fr': 'CFA',
      'en': 'CFA',
    },
    'olw23bw7': {
      'fr': 'FCFA',
      'en': 'FCFA',
    },
    'xt417n9q': {
      'fr': 'FCFA',
      'en': 'FCFA',
    },
    'crtv1ba2': {
      'fr': 'Commission en attente:',
      'en': 'Commission pending:',
    },
    'eiwh7ccq': {
      'fr': ' FCFA',
      'en': 'FCFA',
    },
    'vqb9xzfb': {
      'fr': 'Commission en attente:',
      'en': 'Commission pending:',
    },
    'h4t2gr0q': {
      'fr': 'CFA',
      'en': 'CFA',
    },
    'fks8uqmn': {
      'fr': 'Recevoir',
      'en': 'Receive',
    },
    'oxqdqosw': {
      'fr':
          'Remarque : Subvention hebdomadaire de stockage (FCFA). Veuillez contacter le service client pour en faire la demande. ',
      'en':
          'Note: Weekly storage subsidy (FCFA). Please contact customer service to apply.',
    },
    '4ju4kvly': {
      'fr': 'Code de parrainage',
      'en': 'Referral code',
    },
    'zdav2oxj': {
      'fr': 'Recommandé',
      'en': 'Recommended',
    },
    'c9jqafc7': {
      'fr': 'https://coremine.io...',
      'en': 'https://coremine.io...',
    },
    'sioomdc3': {
      'fr': 'Copier le lien',
      'en': 'Copy link',
    },
    'camxyyrp': {
      'fr':
          'Améliorez votre Niveau CM pour Recevoir un Pourcentage des Revenus de Vos Amis ',
      'en':
          'Improve your CM level to receive a percentage of your friends\' earnings.',
    },
    'i1dzikyq': {
      'fr': '0',
      'en': '0',
    },
    'loy8enj7': {
      'fr': 'Membres Lv1',
      'en': 'Level 1 Members',
    },
    'tniowcpr': {
      'fr': '0',
      'en': '0',
    },
    'g6t4e3uo': {
      'fr': 'Salaire de l\'équipe',
      'en': 'Team salary',
    },
    'e20iwywl': {
      'fr': '0',
      'en': '0',
    },
    'ms5zactk': {
      'fr': 'Membres Lv2',
      'en': 'Level 2 Members',
    },
    'zwu9o182': {
      'fr': '0',
      'en': '0',
    },
    'z06o8fo2': {
      'fr': 'Salaire de l\'équipe',
      'en': 'Team salary',
    },
    '3y33r0yo': {
      'fr': '0',
      'en': '0',
    },
    'ti5h2y1q': {
      'fr': 'Membres Lv3',
      'en': 'Level 3 Members',
    },
    '05gjvfke': {
      'fr': '0',
      'en': '0',
    },
    'kdhwfsub': {
      'fr': 'Salaire de l\'équipe',
      'en': 'Team salary',
    },
    'upqgpg2e': {
      'fr': '0',
      'en': '0',
    },
    'ai055666': {
      'fr': 'Gain total de commission de l\'équipe',
      'en': 'Total team commission earning',
    },
    'fv7fd6fc': {
      'fr': 'Equipe: ',
      'en': 'Team:',
    },
    'lv9v2lmv': {
      'fr': 'Lv1:',
      'en': 'Level 1:',
    },
    'tdabwb4n': {
      'fr': 'ID ',
      'en': 'ID',
    },
    'bp1cpnus': {
      'fr': '1*******',
      'en': '1*******',
    },
    '6b51v625': {
      'fr': 'Hello World',
      'en': 'Hello World',
    },
    'nn6c17eb': {
      'fr': 'Lv',
      'en': 'Lv',
    },
    'm40uw554': {
      'fr': 'Lv1',
      'en': 'Level 1',
    },
    'ix312wl3': {
      'fr': 'Total des recharges de l\'utilisateur',
      'en': 'Total user top-ups',
    },
    'a1vhtrgp': {
      'fr': ' FCFA',
      'en': 'FCFA',
    },
    'z3izzlae': {
      'fr': 'Hello World',
      'en': 'Hello World',
    },
    'knd5pjbb': {
      'fr': 'Home',
      'en': 'Home',
    },
  },
  // bonus
  {
    '0pwejl1n': {
      'fr': 'Inviter des amis pour aider',
      'en': 'Invite friends to help',
    },
    'kwcdu9uq': {
      'fr': 'Grandes récompenses officielles',
      'en': 'Major official awards',
    },
    '6yevcnbu': {
      'fr': 'Mes récompenses',
      'en': 'My awards',
    },
    'r047j5if': {
      'fr': ' FCFA',
      'en': 'FCFA',
    },
    'cs9yep6b': {
      'fr': '0',
      'en': '0',
    },
    'we8cod76': {
      'fr': 'Plus que quelque invitation',
      'en': 'More than just an invitation',
    },
    'hsu2id2c': {
      'fr': ' avant de retirer ',
      'en': 'before removing',
    },
    '0w1m6ybr': {
      'fr': '2000',
      'en': '2000',
    },
    '2z3rkxgq': {
      'fr': 'FCFA',
      'en': 'FCFA',
    },
    '8zrrktb7': {
      'fr': 'Plus que 3.5',
      'en': 'Just over 3.5',
    },
    'kdudflbf': {
      'fr': 'Période de validité ',
      'en': 'Validity period',
    },
    'cb5p32ke': {
      'fr': 'Plus que 3.5',
      'en': 'Just over 3.5',
    },
    't5kjj8o3': {
      'fr': 'Invitez des amis et gagnez des récompenses',
      'en': 'Invite friends and earn rewards',
    },
    'xs2dsz82': {
      'fr': 'Récompenses de loterie ',
      'en': 'Lottery rewards',
    },
    '4j3p2t1d': {
      'fr': '(',
      'en': '(',
    },
    'qd3w548i': {
      'fr': ')',
      'en': ')',
    },
    'ehz278nn': {
      'fr': 'Récompenses de loterie',
      'en': 'Lottery rewards',
    },
    '6gdjp871': {
      'fr': 'Historique des récompenses',
      'en': 'Awards History',
    },
    'eymkp2pp': {
      'fr': '2026-07-29',
      'en': '2026-07-28T23:00:00Z',
    },
    'cyq3e87i': {
      'fr': '+',
      'en': '+',
    },
    '6i21y4xg': {
      'fr': 'FCFA',
      'en': 'FCFA',
    },
    'v9qgapck': {
      'fr': 'Hello World',
      'en': 'Hello World',
    },
    'b60ovpxx': {
      'fr': 'Retrait',
      'en': 'Withdrawal',
    },
    'k9phyjo2': {
      'fr': 'Home',
      'en': 'Home',
    },
  },
  // bonus_jour
  {
    'odbajilz': {
      'fr': 'Connexion quotidienne',
      'en': 'Daily connection',
    },
    'b8m03uy9': {
      'fr': 'Vous pouvez éffectué votre pointage une fois par jours.',
      'en': 'You can check in once a day.',
    },
    'u3b37h22': {
      'fr': '7',
      'en': '7',
    },
    'z7mzza4t': {
      'fr': ' jours',
      'en': 'days',
    },
    'llon9hu4': {
      'fr': '7',
      'en': '7',
    },
    's60qpbe8': {
      'fr': 'Service client',
      'en': 'Customer service',
    },
    'xl4g0fno': {
      'fr': 'Communauté',
      'en': 'Community',
    },
    'p3pe2ts4': {
      'fr': 'Home',
      'en': 'Home',
    },
  },
  // settings
  {
    'fwq3tqng': {
      'fr': 'Paramètres',
      'en': 'Settings',
    },
    '8amdk8wh': {
      'fr': 'Avatar',
      'en': 'Avatar',
    },
    'onzzp7er': {
      'fr': 'Mon ID',
      'en': 'My ID',
    },
    'vqyo7n7e': {
      'fr': 'ID ',
      'en': 'ID',
    },
    'z2jmx116': {
      'fr': '11050628',
      'en': '11050628',
    },
    'wsej7mil': {
      'fr': 'E-mail',
      'en': 'E-mail',
    },
    '8pnqgeuq': {
      'fr': 'test@gmail.com',
      'en': 'test@gmail.com',
    },
    '3b82d01n': {
      'fr': 'WhatsApp',
      'en': 'WhatsApp',
    },
    'iy6nstbf': {
      'fr': '237650066012',
      'en': '237650066012',
    },
    'hifxt08b': {
      'fr': 'Langue',
      'en': 'Language',
    },
    'kjldrvrd': {
      'fr': 'Télécharger l\'application',
      'en': 'Download the app',
    },
    'w5u3v5im': {
      'fr': 'À propos de nous ',
      'en': 'About Us',
    },
    '9bk7dmp5': {
      'fr': 'Sortie sécurisée',
      'en': 'Secure exit',
    },
    'jf276dhk': {
      'fr': 'Home',
      'en': 'Home',
    },
  },
  // lotterie_page
  {
    '0f4s10r4': {
      'fr': 'Home',
      'en': 'Home',
    },
  },
  // gains_cm
  {
    '9i6xmxg0': {
      'fr': 'Gains CM',
      'en': 'CM Gains',
    },
    '1o999y0x': {
      'fr': 'Niveau de CM actuel',
      'en': 'Current CM level',
    },
    'fhmwfjlg': {
      'fr': 'CM',
      'en': 'CM',
    },
    'w5f0eqmk': {
      'fr': '7',
      'en': '7',
    },
    'akcvrras': {
      'fr': 'Ameliorez votre niveau CM pour obtenir davantage de revenus',
      'en': 'Improve your CM level to earn more income',
    },
    '9femd5pi': {
      'fr': 'CM',
      'en': 'CM',
    },
    'r5keowoo': {
      'fr': 'LV1= ',
      'en': 'LV1=',
    },
    'j69sxygv': {
      'fr': 'CM',
      'en': 'CM',
    },
    '6s2srlq4': {
      'fr':
          'vous pouvez inviter 20 amis à s\'inscrire pour augmenter le revenu d\'une machine de 5%',
      'en':
          'You can invite 20 friends to register to increase a machine\'s revenue by 5%.',
    },
    '1bk1dons': {
      'fr': 'Activé le bonus',
      'en': 'Bonus activated',
    },
    'jsxpdni3': {
      'fr': 'Home',
      'en': 'Home',
    },
  },
  // pays
  {
    'odru2z79': {
      'fr': 'Sélectionner le pays',
      'en': 'Select the country',
    },
    'd85mejsw': {
      'fr': 'Confirmer',
      'en': 'Confirm',
    },
    '8j3hcfqa': {
      'fr': 'Entrer le nom du pays',
      'en': 'Enter the country name',
    },
  },
  // confirm_collect
  {
    'qbk9szec': {
      'fr':
          'Découvrez comment augmenté votre revenu journalier en suivant notre ',
      'en': 'Discover how to increase your daily income by following our',
    },
    'qya6iumh': {
      'fr': 'formation.',
      'en': 'training.',
    },
    'geqqtfbs': {
      'fr':
          'Découvrez comment augmenté votre revenu journalier en suivant notre formation',
      'en':
          'Discover how to increase your daily income by following our training',
    },
  },
  // inviter
  {
    'ejyeam7m': {
      'fr': 'Partager le lien \nd\'invitation',
      'en': 'Share the invitation link\n',
    },
    'yg41wtck': {
      'fr': 'Code de parrainage',
      'en': 'Referral code',
    },
    'pvp9h9mt': {
      'fr': 'Recommandé',
      'en': 'Recommended',
    },
    'qzblrfw2': {
      'fr': 'https://coremine.io...',
      'en': 'https://coremine.io...',
    },
    '3tjh8q6u': {
      'fr': 'Copier le lien',
      'en': 'Copy link',
    },
  },
  // lotterie
  {
    'vjh2fwo5': {
      'fr': 'Nombre de tirage disponible',
      'en': 'Number of prints available',
    },
    '3h1y5r5i': {
      'fr': 'Loterie',
      'en': 'Lottery',
    },
  },
  // Success_achat
  {
    'pu8rt3yp': {
      'fr': 'Paiement réussi',
      'en': 'Payment successful',
    },
  },
  // meth_retrait
  {
    'jsk95dkg': {
      'fr': 'Sélectionner le Reseau',
      'en': 'Select the Network',
    },
    'sqzx8seg': {
      'fr': 'Confirmer',
      'en': 'Confirm',
    },
    'pguq93rj': {
      'fr': 'Entrer le nom du pays',
      'en': 'Enter the country name',
    },
  },
  // cm_produit
  {
    '6gu5a8nj': {
      'fr': 'Sélectionner une machine',
      'en': 'Select a machine',
    },
    '3k39fw1x': {
      'fr': 'Sortir',
      'en': 'To go out',
    },
    '9irr8045': {
      'fr': 'Entrer le nom de la machine',
      'en': 'Enter the machine name',
    },
    '1k67mha4': {
      'fr': 'FCFA',
      'en': 'FCFA',
    },
    'hfmhd63a': {
      'fr': '450FCFA',
      'en': '450 FCFA',
    },
    'v44k6jdk': {
      'fr': 'FCFA',
      'en': 'FCFA',
    },
    'x164egyl': {
      'fr': '450FCFA',
      'en': '450 FCFA',
    },
  },
  // succes
  {
    'xbdqxf3a': {
      'fr': 'Opération terminé',
      'en': 'Operation complete',
    },
  },
  // Miscellaneous
  {
    'itp8ikhz': {
      'fr': '',
      'en': '',
    },
    '4ch3663v': {
      'fr': '',
      'en': '',
    },
    'va2elsmt': {
      'fr': '',
      'en': '',
    },
    '32fmgzt9': {
      'fr': '',
      'en': '',
    },
    '5i8xsxid': {
      'fr': '',
      'en': '',
    },
    'mga5bz2z': {
      'fr': '',
      'en': '',
    },
    't95s35bm': {
      'fr': '',
      'en': '',
    },
    'cvwthguy': {
      'fr': '',
      'en': '',
    },
    'ngcw0zio': {
      'fr': '',
      'en': '',
    },
    'ny1gse3k': {
      'fr': '',
      'en': '',
    },
    'p8nn8zvi': {
      'fr': '',
      'en': '',
    },
    'phb95r7p': {
      'fr': '',
      'en': '',
    },
    '2o924lq3': {
      'fr': '',
      'en': '',
    },
    'pnllok3e': {
      'fr': '',
      'en': '',
    },
    '18tc5k70': {
      'fr': '',
      'en': '',
    },
    '8q8fwcof': {
      'fr': '',
      'en': '',
    },
    'fj3wv11v': {
      'fr': '',
      'en': '',
    },
    '5vyolmps': {
      'fr': '',
      'en': '',
    },
    'bdigppk6': {
      'fr': '',
      'en': '',
    },
    '7pmzo52f': {
      'fr': '',
      'en': '',
    },
    'y2qkj9s4': {
      'fr': '',
      'en': '',
    },
    'com24gwa': {
      'fr': '',
      'en': '',
    },
    'oifhjza7': {
      'fr': '',
      'en': '',
    },
    'i9mroj5y': {
      'fr': '',
      'en': '',
    },
    'lywyg52h': {
      'fr': '',
      'en': '',
    },
    'x4suirzh': {
      'fr': '',
      'en': '',
    },
  },
].reduce((a, b) => a..addAll(b));
