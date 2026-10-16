// All 64 districts of Bangladesh grouped by their 8 divisions, with Bangla names,
// common alternative spellings (for search) and major areas (upazilas, plus city
// neighbourhoods for the largest cities). The English name is the value stored on the server.
//
// Areas are encoded as "English|বাংলা" pairs separated by commas to keep this file compact.

class Area {
  final String en, bn;
  const Area(this.en, this.bn);
}

class District {
  final String en, bn, division;
  final List<String> aliases;
  final String _areas;

  const District(this.en, this.bn, this.division, this._areas, [this.aliases = const []]);

  List<Area> get areas => [
    for (final pair in _areas.split(','))
      if (pair.contains('|')) Area(pair.split('|')[0].trim(), pair.split('|')[1].trim()),
  ];
}

class Division {
  final String en, bn;
  const Division(this.en, this.bn);
}

const divisions = [
  Division('Barishal', 'বরিশাল'),
  Division('Chattogram', 'চট্টগ্রাম'),
  Division('Dhaka', 'ঢাকা'),
  Division('Khulna', 'খুলনা'),
  Division('Mymensingh', 'ময়মনসিংহ'),
  Division('Rajshahi', 'রাজশাহী'),
  Division('Rangpur', 'রংপুর'),
  Division('Sylhet', 'সিলেট'),
];

const allDistricts = <District>[
  // ---- Barishal division (6) ----
  District(
    'Barguna',
    'বরগুনা',
    'Barishal',
    'Amtali|আমতলী,Bamna|বামনা,Barguna Sadar|বরগুনা সদর,Betagi|বেতাগী,Patharghata|পাথরঘাটা,Taltali|তালতলী',
  ),
  District(
    'Barishal',
    'বরিশাল',
    'Barishal',
    'Agailjhara|আগৈলঝাড়া,Babuganj|বাবুগঞ্জ,Bakerganj|বাকেরগঞ্জ,Banaripara|বানারীপাড়া,Barishal Sadar|বরিশাল সদর,'
        'Gournadi|গৌরনদী,Hizla|হিজলা,Mehendiganj|মেহেন্দিগঞ্জ,Muladi|মুলাদী,Nathullabad|নথুল্লাবাদ,'
        'Rupatoli|রূপাতলী,Wazirpur|উজিরপুর',
    ['Barisal'],
  ),
  District(
    'Bhola',
    'ভোলা',
    'Barishal',
    'Bhola Sadar|ভোলা সদর,Borhanuddin|বোরহানউদ্দিন,Char Fasson|চরফ্যাশন,Daulatkhan|দৌলতখান,Lalmohan|লালমোহন,'
        'Manpura|মনপুরা,Tazumuddin|তজুমদ্দিন',
  ),
  District(
    'Jhalokati',
    'ঝালকাঠি',
    'Barishal',
    'Jhalokati Sadar|ঝালকাঠি সদর,Kathalia|কাঁঠালিয়া,Nalchity|নলছিটি,Rajapur|রাজাপুর',
    ['Jhalakati', 'Jhalakathi'],
  ),
  District(
    'Patuakhali',
    'পটুয়াখালী',
    'Barishal',
    'Bauphal|বাউফল,Dashmina|দশমিনা,Dumki|দুমকি,Galachipa|গলাচিপা,Kalapara|কলাপাড়া,Kuakata|কুয়াকাটা,'
        'Mirzaganj|মির্জাগঞ্জ,Patuakhali Sadar|পটুয়াখালী সদর,Rangabali|রাঙ্গাবালী',
  ),
  District(
    'Pirojpur',
    'পিরোজপুর',
    'Barishal',
    'Bhandaria|ভান্ডারিয়া,Indurkani|ইন্দুরকানী,Kawkhali|কাউখালী,Mathbaria|মঠবাড়িয়া,Nazirpur|নাজিরপুর,'
        'Nesarabad|নেছারাবাদ,Pirojpur Sadar|পিরোজপুর সদর',
  ),

  // ---- Chattogram division (11) ----
  District(
    'Bandarban',
    'বান্দরবান',
    'Chattogram',
    'Alikadam|আলীকদম,Bandarban Sadar|বান্দরবান সদর,Lama|লামা,Naikhongchhari|নাইক্ষ্যংছড়ি,Rowangchhari|রোয়াংছড়ি,'
        'Ruma|রুমা,Thanchi|থানচি',
  ),
  District(
    'Brahmanbaria',
    'ব্রাহ্মণবাড়িয়া',
    'Chattogram',
    'Akhaura|আখাউড়া,Ashuganj|আশুগঞ্জ,Bancharampur|বাঞ্ছারামপুর,Bijoynagar|বিজয়নগর,'
        'Brahmanbaria Sadar|ব্রাহ্মণবাড়িয়া সদর,Kasba|কসবা,Nabinagar|নবীনগর,Nasirnagar|নাসিরনগর,Sarail|সরাইল',
    ['B. Baria', 'Bbaria'],
  ),
  District(
    'Chandpur',
    'চাঁদপুর',
    'Chattogram',
    'Chandpur Sadar|চাঁদপুর সদর,Faridganj|ফরিদগঞ্জ,Haimchar|হাইমচর,Haziganj|হাজীগঞ্জ,Kachua|কচুয়া,'
        'Matlab Dakshin|মতলব দক্ষিণ,Matlab Uttar|মতলব উত্তর,Shahrasti|শাহরাস্তি',
  ),
  District(
    'Chattogram',
    'চট্টগ্রাম',
    'Chattogram',
    'Agrabad|আগ্রাবাদ,Bakalia|বাকলিয়া,Bandar|বন্দর,Bayezid|বায়েজিদ,Chandgaon|চান্দগাঁও,Chawkbazar|চকবাজার,'
        'Double Mooring|ডবলমুরিং,GEC Circle|জিইসি মোড়,Halishahar|হালিশহর,Khulshi|খুলশী,Kotwali|কোতোয়ালী,'
        'Pahartali|পাহাড়তলী,Panchlaish|পাঁচলাইশ,Patenga|পতেঙ্গা,Anwara|আনোয়ারা,Banshkhali|বাঁশখালী,'
        'Boalkhali|বোয়ালখালী,Chandanaish|চন্দনাইশ,Fatikchhari|ফটিকছড়ি,Hathazari|হাটহাজারী,Karnaphuli|কর্ণফুলী,'
        'Lohagara|লোহাগাড়া,Mirsharai|মীরসরাই,Patiya|পটিয়া,Rangunia|রাঙ্গুনিয়া,Raozan|রাউজান,Sandwip|সন্দ্বীপ,'
        'Satkania|সাতকানিয়া,Sitakunda|সীতাকুণ্ড',
    ['Chittagong', 'Ctg'],
  ),
  District(
    "Cox's Bazar",
    'কক্সবাজার',
    'Chattogram',
    "Chakaria|চকরিয়া,Cox's Bazar Sadar|কক্সবাজার সদর,Eidgaon|ঈদগাঁও,Kutubdia|কুতুবদিয়া,Maheshkhali|মহেশখালী,"
        'Pekua|পেকুয়া,Ramu|রামু,Teknaf|টেকনাফ,Ukhia|উখিয়া',
    ['Coxs Bazar', 'Cox Bazar'],
  ),
  District(
    'Cumilla',
    'কুমিল্লা',
    'Chattogram',
    'Barura|বরুড়া,Brahmanpara|ব্রাহ্মণপাড়া,Burichang|বুড়িচং,Chandina|চান্দিনা,Chauddagram|চৌদ্দগ্রাম,'
        'Cumilla Adarsha Sadar|কুমিল্লা আদর্শ সদর,Cumilla Sadar Dakshin|কুমিল্লা সদর দক্ষিণ,Daudkandi|দাউদকান্দি,'
        'Debidwar|দেবিদ্বার,Homna|হোমনা,Laksam|লাকসাম,Lalmai|লালমাই,Meghna|মেঘনা,Monohorgonj|মনোহরগঞ্জ,'
        'Muradnagar|মুরাদনগর,Nangalkot|নাঙ্গলকোট,Titas|তিতাস',
    ['Comilla'],
  ),
  District(
    'Feni',
    'ফেনী',
    'Chattogram',
    'Chhagalnaiya|ছাগলনাইয়া,Daganbhuiyan|দাগনভূঞা,Feni Sadar|ফেনী সদর,Fulgazi|ফুলগাজী,Parshuram|পরশুরাম,'
        'Sonagazi|সোনাগাজী',
  ),
  District(
    'Khagrachhari',
    'খাগড়াছড়ি',
    'Chattogram',
    'Dighinala|দীঘিনালা,Guimara|গুইমারা,Khagrachhari Sadar|খাগড়াছড়ি সদর,Lakshmichhari|লক্ষ্মীছড়ি,'
        'Mahalchhari|মহালছড়ি,Manikchhari|মানিকছড়ি,Matiranga|মাটিরাঙ্গা,Panchhari|পানছড়ি,Ramgarh|রামগড়',
    ['Khagrachari'],
  ),
  District(
    'Lakshmipur',
    'লক্ষ্মীপুর',
    'Chattogram',
    'Kamalnagar|কমলনগর,Lakshmipur Sadar|লক্ষ্মীপুর সদর,Raipur|রায়পুর,Ramganj|রামগঞ্জ,Ramgati|রামগতি',
    ['Laxmipur'],
  ),
  District(
    'Noakhali',
    'নোয়াখালী',
    'Chattogram',
    'Begumganj|বেগমগঞ্জ,Chatkhil|চাটখিল,Companiganj|কোম্পানীগঞ্জ,Hatiya|হাতিয়া,Kabirhat|কবিরহাট,'
        'Maijdee|মাইজদী,Noakhali Sadar|নোয়াখালী সদর,Senbagh|সেনবাগ,Sonaimuri|সোনাইমুড়ী,Subarnachar|সুবর্ণচর',
  ),
  District(
    'Rangamati',
    'রাঙ্গামাটি',
    'Chattogram',
    'Baghaichhari|বাঘাইছড়ি,Barkal|বরকল,Belaichhari|বিলাইছড়ি,Juraichhari|জুরাছড়ি,Kaptai|কাপ্তাই,'
        'Kawkhali|কাউখালী,Langadu|লংগদু,Naniarchar|নানিয়ারচর,Rajasthali|রাজস্থলী,Rangamati Sadar|রাঙ্গামাটি সদর',
  ),

  // ---- Dhaka division (13) ----
  District(
    'Dhaka',
    'ঢাকা',
    'Dhaka',
    'Badda|বাড্ডা,Banani|বনানী,Bashundhara|বসুন্ধরা,Demra|ডেমরা,Dhanmondi|ধানমন্ডি,Farmgate|ফার্মগেট,'
        'Gulshan|গুলশান,Jatrabari|যাত্রাবাড়ী,Khilgaon|খিলগাঁও,Lalbagh|লালবাগ,Malibagh|মালিবাগ,Mirpur|মিরপুর,'
        'Mohakhali|মহাখালী,Mohammadpur|মোহাম্মদপুর,Motijheel|মতিঝিল,Old Dhaka|পুরান ঢাকা,Rampura|রামপুরা,'
        'Shahbagh|শাহবাগ,Tejgaon|তেজগাঁও,Uttara|উত্তরা,Dhamrai|ধামরাই,Dohar|দোহার,Keraniganj|কেরানীগঞ্জ,'
        'Nawabganj|নবাবগঞ্জ,Savar|সাভার',
  ),
  District(
    'Faridpur',
    'ফরিদপুর',
    'Dhaka',
    'Alfadanga|আলফাডাঙ্গা,Bhanga|ভাঙ্গা,Boalmari|বোয়ালমারী,Charbhadrasan|চরভদ্রাসন,Faridpur Sadar|ফরিদপুর সদর,'
        'Madhukhali|মধুখালী,Nagarkanda|নগরকান্দা,Sadarpur|সদরপুর,Saltha|সালথা',
  ),
  District(
    'Gazipur',
    'গাজীপুর',
    'Dhaka',
    'Gazipur Sadar|গাজীপুর সদর,Joydebpur|জয়দেবপুর,Kaliakair|কালিয়াকৈর,Kaliganj|কালীগঞ্জ,Kapasia|কাপাসিয়া,'
        'Sreepur|শ্রীপুর,Tongi|টঙ্গী',
  ),
  District(
    'Gopalganj',
    'গোপালগঞ্জ',
    'Dhaka',
    'Gopalganj Sadar|গোপালগঞ্জ সদর,Kashiani|কাশিয়ানী,Kotalipara|কোটালীপাড়া,Muksudpur|মুকসুদপুর,'
        'Tungipara|টুঙ্গিপাড়া',
  ),
  District(
    'Kishoreganj',
    'কিশোরগঞ্জ',
    'Dhaka',
    'Austagram|অষ্টগ্রাম,Bajitpur|বাজিতপুর,Bhairab|ভৈরব,Hossainpur|হোসেনপুর,Itna|ইটনা,Karimganj|করিমগঞ্জ,'
        'Katiadi|কটিয়াদী,Kishoreganj Sadar|কিশোরগঞ্জ সদর,Kuliarchar|কুলিয়ারচর,Mithamain|মিঠামইন,Nikli|নিকলী,'
        'Pakundia|পাকুন্দিয়া,Tarail|তাড়াইল',
    ['Kishorganj'],
  ),
  District(
    'Madaripur',
    'মাদারীপুর',
    'Dhaka',
    'Dasar|ডাসার,Kalkini|কালকিনি,Madaripur Sadar|মাদারীপুর সদর,Rajoir|রাজৈর,Shibchar|শিবচর',
  ),
  District(
    'Manikganj',
    'মানিকগঞ্জ',
    'Dhaka',
    'Daulatpur|দৌলতপুর,Ghior|ঘিওর,Harirampur|হরিরামপুর,Manikganj Sadar|মানিকগঞ্জ সদর,Saturia|সাটুরিয়া,'
        'Shivalaya|শিবালয়,Singair|সিংগাইর',
  ),
  District(
    'Munshiganj',
    'মুন্সিগঞ্জ',
    'Dhaka',
    'Gazaria|গজারিয়া,Lohajang|লৌহজং,Munshiganj Sadar|মুন্সিগঞ্জ সদর,Sirajdikhan|সিরাজদিখান,Sreenagar|শ্রীনগর,'
        'Tongibari|টংগিবাড়ী',
  ),
  District(
    'Narayanganj',
    'নারায়ণগঞ্জ',
    'Dhaka',
    'Araihazar|আড়াইহাজার,Bandar|বন্দর,Fatullah|ফতুল্লা,Narayanganj Sadar|নারায়ণগঞ্জ সদর,Rupganj|রূপগঞ্জ,'
        'Siddhirganj|সিদ্ধিরগঞ্জ,Sonargaon|সোনারগাঁও',
  ),
  District(
    'Narsingdi',
    'নরসিংদী',
    'Dhaka',
    'Belabo|বেলাবো,Monohardi|মনোহরদী,Narsingdi Sadar|নরসিংদী সদর,Palash|পলাশ,Raipura|রায়পুরা,Shibpur|শিবপুর',
    ['Narshingdi'],
  ),
  District(
    'Rajbari',
    'রাজবাড়ী',
    'Dhaka',
    'Baliakandi|বালিয়াকান্দি,Goalanda|গোয়ালন্দ,Kalukhali|কালুখালী,Pangsha|পাংশা,Rajbari Sadar|রাজবাড়ী সদর',
  ),
  District(
    'Shariatpur',
    'শরীয়তপুর',
    'Dhaka',
    'Bhedarganj|ভেদরগঞ্জ,Damudya|ডামুড্যা,Gosairhat|গোসাইরহাট,Naria|নড়িয়া,Shariatpur Sadar|শরীয়তপুর সদর,'
        'Zajira|জাজিরা',
  ),
  District(
    'Tangail',
    'টাঙ্গাইল',
    'Dhaka',
    'Basail|বাসাইল,Bhuapur|ভূঞাপুর,Delduar|দেলদুয়ার,Dhanbari|ধনবাড়ী,Ghatail|ঘাটাইল,Gopalpur|গোপালপুর,'
        'Kalihati|কালিহাতী,Madhupur|মধুপুর,Mirzapur|মির্জাপুর,Nagarpur|নাগরপুর,Sakhipur|সখিপুর,'
        'Tangail Sadar|টাঙ্গাইল সদর',
  ),

  // ---- Khulna division (10) ----
  District(
    'Bagerhat',
    'বাগেরহাট',
    'Khulna',
    'Bagerhat Sadar|বাগেরহাট সদর,Chitalmari|চিতলমারী,Fakirhat|ফকিরহাট,Kachua|কচুয়া,Mollahat|মোল্লাহাট,'
        'Mongla|মোংলা,Morrelganj|মোড়েলগঞ্জ,Rampal|রামপাল,Sarankhola|শরণখোলা',
  ),
  District(
    'Chuadanga',
    'চুয়াডাঙ্গা',
    'Khulna',
    'Alamdanga|আলমডাঙ্গা,Chuadanga Sadar|চুয়াডাঙ্গা সদর,Damurhuda|দামুড়হুদা,Jibannagar|জীবননগর',
  ),
  District(
    'Jashore',
    'যশোর',
    'Khulna',
    'Abhaynagar|অভয়নগর,Bagherpara|বাঘারপাড়া,Benapole|বেনাপোল,Chaugachha|চৌগাছা,Jashore Sadar|যশোর সদর,'
        'Jhikargachha|ঝিকরগাছা,Keshabpur|কেশবপুর,Manirampur|মণিরামপুর,Sharsha|শার্শা',
    ['Jessore'],
  ),
  District(
    'Jhenaidah',
    'ঝিনাইদহ',
    'Khulna',
    'Harinakunda|হরিণাকুণ্ডু,Jhenaidah Sadar|ঝিনাইদহ সদর,Kaliganj|কালীগঞ্জ,Kotchandpur|কোটচাঁদপুর,'
        'Maheshpur|মহেশপুর,Shailkupa|শৈলকুপা',
  ),
  District(
    'Khulna',
    'খুলনা',
    'Khulna',
    'Daulatpur|দৌলতপুর,Khalishpur|খালিশপুর,Khan Jahan Ali|খানজাহান আলী,Sonadanga|সোনাডাঙ্গা,'
        'Batiaghata|বটিয়াঘাটা,Dacope|দাকোপ,Dighalia|দিঘলিয়া,Dumuria|ডুমুরিয়া,Koyra|কয়রা,Paikgachha|পাইকগাছা,'
        'Phultala|ফুলতলা,Rupsha|রূপসা,Terokhada|তেরখাদা',
  ),
  District(
    'Kushtia',
    'কুষ্টিয়া',
    'Khulna',
    'Bheramara|ভেড়ামারা,Daulatpur|দৌলতপুর,Khoksa|খোকসা,Kumarkhali|কুমারখালী,Kushtia Sadar|কুষ্টিয়া সদর,'
        'Mirpur|মিরপুর',
  ),
  District(
    'Magura',
    'মাগুরা',
    'Khulna',
    'Magura Sadar|মাগুরা সদর,Mohammadpur|মহম্মদপুর,Shalikha|শালিখা,Sreepur|শ্রীপুর',
  ),
  District('Meherpur', 'মেহেরপুর', 'Khulna', 'Gangni|গাংনী,Meherpur Sadar|মেহেরপুর সদর,Mujibnagar|মুজিবনগর'),
  District('Narail', 'নড়াইল', 'Khulna', 'Kalia|কালিয়া,Lohagara|লোহাগড়া,Narail Sadar|নড়াইল সদর'),
  District(
    'Satkhira',
    'সাতক্ষীরা',
    'Khulna',
    'Assasuni|আশাশুনি,Debhata|দেবহাটা,Kalaroa|কলারোয়া,Kaliganj|কালীগঞ্জ,Satkhira Sadar|সাতক্ষীরা সদর,'
        'Shyamnagar|শ্যামনগর,Tala|তালা',
  ),

  // ---- Mymensingh division (4) ----
  District(
    'Jamalpur',
    'জামালপুর',
    'Mymensingh',
    'Bakshiganj|বকশীগঞ্জ,Dewanganj|দেওয়ানগঞ্জ,Islampur|ইসলামপুর,Jamalpur Sadar|জামালপুর সদর,'
        'Madarganj|মাদারগঞ্জ,Melandaha|মেলান্দহ,Sarishabari|সরিষাবাড়ী',
  ),
  District(
    'Mymensingh',
    'ময়মনসিংহ',
    'Mymensingh',
    'Bhaluka|ভালুকা,Dhobaura|ধোবাউড়া,Fulbaria|ফুলবাড়িয়া,Gaffargaon|গফরগাঁও,Gauripur|গৌরীপুর,'
        'Haluaghat|হালুয়াঘাট,Ishwarganj|ঈশ্বরগঞ্জ,Muktagachha|মুক্তাগাছা,Mymensingh Sadar|ময়মনসিংহ সদর,'
        'Nandail|নান্দাইল,Phulpur|ফুলপুর,Tarakanda|তারাকান্দা,Trishal|ত্রিশাল',
  ),
  District(
    'Netrokona',
    'নেত্রকোণা',
    'Mymensingh',
    'Atpara|আটপাড়া,Barhatta|বারহাট্টা,Durgapur|দুর্গাপুর,Kalmakanda|কলমাকান্দা,Kendua|কেন্দুয়া,'
        'Khaliajuri|খালিয়াজুরী,Madan|মদন,Mohanganj|মোহনগঞ্জ,Netrokona Sadar|নেত্রকোণা সদর,Purbadhala|পূর্বধলা',
    ['Netrakona'],
  ),
  District(
    'Sherpur',
    'শেরপুর',
    'Mymensingh',
    'Jhenaigati|ঝিনাইগাতী,Nakla|নকলা,Nalitabari|নালিতাবাড়ী,Sherpur Sadar|শেরপুর সদর,Sreebardi|শ্রীবরদী',
  ),

  // ---- Rajshahi division (8) ----
  District(
    'Bogura',
    'বগুড়া',
    'Rajshahi',
    'Adamdighi|আদমদীঘি,Bogura Sadar|বগুড়া সদর,Dhunat|ধুনট,Dhupchanchia|দুপচাঁচিয়া,Gabtali|গাবতলী,'
        'Kahaloo|কাহালু,Nandigram|নন্দীগ্রাম,Sariakandi|সারিয়াকান্দি,Shajahanpur|শাজাহানপুর,Sherpur|শেরপুর,'
        'Shibganj|শিবগঞ্জ,Sonatala|সোনাতলা',
    ['Bogra'],
  ),
  District(
    'Chapai Nawabganj',
    'চাঁপাইনবাবগঞ্জ',
    'Rajshahi',
    'Bholahat|ভোলাহাট,Chapai Nawabganj Sadar|চাঁপাইনবাবগঞ্জ সদর,Gomastapur|গোমস্তাপুর,Nachole|নাচোল,'
        'Shibganj|শিবগঞ্জ',
    ['Chapainawabganj', 'Nawabganj'],
  ),
  District(
    'Joypurhat',
    'জয়পুরহাট',
    'Rajshahi',
    'Akkelpur|আক্কেলপুর,Joypurhat Sadar|জয়পুরহাট সদর,Kalai|কালাই,Khetlal|ক্ষেতলাল,Panchbibi|পাঁচবিবি',
  ),
  District(
    'Naogaon',
    'নওগাঁ',
    'Rajshahi',
    'Atrai|আত্রাই,Badalgachhi|বদলগাছী,Dhamoirhat|ধামইরহাট,Manda|মান্দা,Mohadevpur|মহাদেবপুর,'
        'Naogaon Sadar|নওগাঁ সদর,Niamatpur|নিয়ামতপুর,Patnitala|পত্নীতলা,Porsha|পোরশা,Raninagar|রাণীনগর,'
        'Sapahar|সাপাহার',
  ),
  District(
    'Natore',
    'নাটোর',
    'Rajshahi',
    'Bagatipara|বাগাতিপাড়া,Baraigram|বড়াইগ্রাম,Gurudaspur|গুরুদাসপুর,Lalpur|লালপুর,Naldanga|নলডাঙ্গা,'
        'Natore Sadar|নাটোর সদর,Singra|সিংড়া',
  ),
  District(
    'Pabna',
    'পাবনা',
    'Rajshahi',
    'Atgharia|আটঘরিয়া,Bera|বেড়া,Bhangura|ভাঙ্গুড়া,Chatmohar|চাটমোহর,Faridpur|ফরিদপুর,Ishwardi|ঈশ্বরদী,'
        'Pabna Sadar|পাবনা সদর,Santhia|সাঁথিয়া,Sujanagar|সুজানগর',
  ),
  District(
    'Rajshahi',
    'রাজশাহী',
    'Rajshahi',
    'Boalia|বোয়ালিয়া,Motihar|মতিহার,Rajpara|রাজপাড়া,Shah Makhdum|শাহ মখদুম,Bagha|বাঘা,Bagmara|বাগমারা,'
        'Charghat|চারঘাট,Durgapur|দুর্গাপুর,Godagari|গোদাগাড়ী,Mohanpur|মোহনপুর,Paba|পবা,Puthia|পুঠিয়া,'
        'Tanore|তানোর',
  ),
  District(
    'Sirajganj',
    'সিরাজগঞ্জ',
    'Rajshahi',
    'Belkuchi|বেলকুচি,Chauhali|চৌহালী,Kamarkhanda|কামারখন্দ,Kazipur|কাজীপুর,Raiganj|রায়গঞ্জ,'
        'Shahjadpur|শাহজাদপুর,Sirajganj Sadar|সিরাজগঞ্জ সদর,Tarash|তাড়াশ,Ullahpara|উল্লাপাড়া',
  ),

  // ---- Rangpur division (8) ----
  District(
    'Dinajpur',
    'দিনাজপুর',
    'Rangpur',
    'Birampur|বিরামপুর,Birganj|বীরগঞ্জ,Biral|বিরল,Bochaganj|বোচাগঞ্জ,Chirirbandar|চিরিরবন্দর,'
        'Dinajpur Sadar|দিনাজপুর সদর,Fulbari|ফুলবাড়ী,Ghoraghat|ঘোড়াঘাট,Hakimpur|হাকিমপুর,Kaharole|কাহারোল,'
        'Khansama|খানসামা,Nawabganj|নবাবগঞ্জ,Parbatipur|পার্বতীপুর',
  ),
  District(
    'Gaibandha',
    'গাইবান্ধা',
    'Rangpur',
    'Fulchhari|ফুলছড়ি,Gaibandha Sadar|গাইবান্ধা সদর,Gobindaganj|গোবিন্দগঞ্জ,Palashbari|পলাশবাড়ী,'
        'Sadullapur|সাদুল্লাপুর,Saghata|সাঘাটা,Sundarganj|সুন্দরগঞ্জ',
  ),
  District(
    'Kurigram',
    'কুড়িগ্রাম',
    'Rangpur',
    'Bhurungamari|ভুরুঙ্গামারী,Char Rajibpur|চর রাজিবপুর,Chilmari|চিলমারী,Kurigram Sadar|কুড়িগ্রাম সদর,'
        'Nageshwari|নাগেশ্বরী,Phulbari|ফুলবাড়ী,Rajarhat|রাজারহাট,Raomari|রৌমারী,Ulipur|উলিপুর',
  ),
  District(
    'Lalmonirhat',
    'লালমনিরহাট',
    'Rangpur',
    'Aditmari|আদিতমারী,Hatibandha|হাতীবান্ধা,Kaliganj|কালীগঞ্জ,Lalmonirhat Sadar|লালমনিরহাট সদর,'
        'Patgram|পাটগ্রাম',
  ),
  District(
    'Nilphamari',
    'নীলফামারী',
    'Rangpur',
    'Dimla|ডিমলা,Domar|ডোমার,Jaldhaka|জলঢাকা,Kishoreganj|কিশোরগঞ্জ,Nilphamari Sadar|নীলফামারী সদর,'
        'Saidpur|সৈয়দপুর',
  ),
  District(
    'Panchagarh',
    'পঞ্চগড়',
    'Rangpur',
    'Atwari|আটোয়ারী,Boda|বোদা,Debiganj|দেবীগঞ্জ,Panchagarh Sadar|পঞ্চগড় সদর,Tetulia|তেঁতুলিয়া',
  ),
  District(
    'Rangpur',
    'রংপুর',
    'Rangpur',
    'Badarganj|বদরগঞ্জ,Gangachhara|গংগাচড়া,Kaunia|কাউনিয়া,Mithapukur|মিঠাপুকুর,Pirgachha|পীরগাছা,'
        'Pirganj|পীরগঞ্জ,Rangpur Sadar|রংপুর সদর,Taraganj|তারাগঞ্জ',
  ),
  District(
    'Thakurgaon',
    'ঠাকুরগাঁও',
    'Rangpur',
    'Baliadangi|বালিয়াডাঙ্গী,Haripur|হরিপুর,Pirganj|পীরগঞ্জ,Ranisankail|রাণীশংকৈল,'
        'Thakurgaon Sadar|ঠাকুরগাঁও সদর',
  ),

  // ---- Sylhet division (4) ----
  District(
    'Habiganj',
    'হবিগঞ্জ',
    'Sylhet',
    'Ajmiriganj|আজমিরীগঞ্জ,Bahubal|বাহুবল,Baniachong|বানিয়াচং,Chunarughat|চুনারুঘাট,Habiganj Sadar|হবিগঞ্জ সদর,'
        'Lakhai|লাখাই,Madhabpur|মাধবপুর,Nabiganj|নবীগঞ্জ,Shayestaganj|শায়েস্তাগঞ্জ',
    ['Hobiganj'],
  ),
  District(
    'Moulvibazar',
    'মৌলভীবাজার',
    'Sylhet',
    'Barlekha|বড়লেখা,Juri|জুড়ী,Kamalganj|কমলগঞ্জ,Kulaura|কুলাউড়া,Moulvibazar Sadar|মৌলভীবাজার সদর,'
        'Rajnagar|রাজনগর,Sreemangal|শ্রীমঙ্গল',
    ['Maulvibazar'],
  ),
  District(
    'Sunamganj',
    'সুনামগঞ্জ',
    'Sylhet',
    'Bishwambharpur|বিশ্বম্ভরপুর,Chhatak|ছাতক,Derai|দিরাই,Dharamapasha|ধর্মপাশা,Dowarabazar|দোয়ারাবাজার,'
        'Jagannathpur|জগন্নাথপুর,Jamalganj|জামালগঞ্জ,Madhyanagar|মধ্যনগর,Shalla|শাল্লা,Shantiganj|শান্তিগঞ্জ,'
        'Sunamganj Sadar|সুনামগঞ্জ সদর,Tahirpur|তাহিরপুর',
  ),
  District(
    'Sylhet',
    'সিলেট',
    'Sylhet',
    'Amberkhana|আম্বরখানা,Upashahar|উপশহর,Zindabazar|জিন্দাবাজার,Balaganj|বালাগঞ্জ,Beanibazar|বিয়ানীবাজার,'
        'Bishwanath|বিশ্বনাথ,Companiganj|কোম্পানীগঞ্জ,Dakshin Surma|দক্ষিণ সুরমা,Fenchuganj|ফেঞ্চুগঞ্জ,'
        'Golapganj|গোলাপগঞ্জ,Gowainghat|গোয়াইনঘাট,Jaintiapur|জৈন্তাপুর,Kanaighat|কানাইঘাট,'
        'Osmani Nagar|ওসমানীনগর,Sylhet Sadar|সিলেট সদর,Zakiganj|জকিগঞ্জ',
  ),
];

final _byName = {for (final d in allDistricts) d.en: d};

/// District by stored English name; also accepts old spellings such as "Chittagong".
District? findDistrict(String? name) {
  if (name == null || name.isEmpty) return null;
  final exact = _byName[name];
  if (exact != null) return exact;
  final lower = name.toLowerCase();
  for (final d in allDistricts) {
    if (d.en.toLowerCase() == lower || d.aliases.any((a) => a.toLowerCase() == lower)) return d;
  }
  return null;
}

List<District> districtsOf(String division) => allDistricts.where((d) => d.division == division).toList();

/// Case-insensitive match on English name, Bangla name or alias.
bool districtMatches(District d, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  return d.en.toLowerCase().contains(q) || d.bn.contains(q) || d.aliases.any((a) => a.toLowerCase().contains(q));
}

bool areaMatches(Area a, String query) {
  final q = query.trim().toLowerCase();
  return q.isEmpty || a.en.toLowerCase().contains(q) || a.bn.contains(q);
}
