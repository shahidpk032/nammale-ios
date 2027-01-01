import Foundation

// 2.5.0 #92: bundled duas (same text as Android ui/V250.kt), offline.
enum Duas {
    static let afuww = Dua("Laylat al-Qadr dua", "اللَّهُمَّ إِنَّكَ عَفُوٌّ تُحِبُّ الْعَفْوَ فَاعْفُ عَنِّي",
    "Allahumma innaka 'afuwwun tuhibbul-'afwa fa'fu 'anni.", "O Allah, You are the One who pardons and You love to pardon, so pardon me.", 1,
    "Aisha asked what she should say if she knew which night was Laylat al-Qadr. He ﷺ said: say \"Allahumma innaka 'afuwwun tuhibbul-'afwa fa'fu 'anni\".",
    "Jami' at-Tirmidhi 3513 (graded sahih)")
    static let istighfar = Dua("Sayyid al-Istighfar (master of seeking forgiveness)",
        "اللَّهُمَّ أَنْتَ رَبِّي لَا إِلَهَ إِلَّا أَنْتَ، خَلَقْتَنِي وَأَنَا عَبْدُكَ، وَأَنَا عَلَى عَهْدِكَ وَوَعْدِكَ مَا اسْتَطَعْتُ، أَعُوذُ بِكَ مِنْ شَرِّ مَا صَنَعْتُ، أَبُوءُ لَكَ بِنِعْمَتِكَ عَلَيَّ، وَأَبُوءُ لَكَ بِذَنْبِي فَاغْفِرْ لِي، فَإِنَّهُ لَا يَغْفِرُ الذُّنُوبَ إِلَّا أَنْتَ",
        "Allahumma anta rabbi la ilaha illa anta, khalaqtani wa ana 'abduka, wa ana 'ala 'ahdika wa wa'dika mastata'tu, a'udhu bika min sharri ma sana'tu, abu'u laka bini'matika 'alayya, wa abu'u laka bidhanbi faghfir li, fa innahu la yaghfirudh-dhunuba illa anta.",
        "O Allah, You are my Lord, there is no god but You. You created me and I am Your servant, and I keep Your covenant and promise as best I can. I seek refuge in You from the evil I have done. I acknowledge Your favour upon me and I acknowledge my sin, so forgive me, for none forgives sins except You.",
        1, "Whoever says it during the day with firm faith and dies that day before evening will be among the people of Paradise, and whoever says it at night with firm faith and dies before morning will be among the people of Paradise. (Narrated by Shaddad ibn Aws)",
        "Sahih al-Bukhari 6306")
    static let subhan100 = Dua("SubhanAllahi wa bihamdihi",
        "سُبْحَانَ اللَّهِ وَبِحَمْدِهِ", "SubhanAllahi wa bihamdihi.", "Glory be to Allah and all praise is His.",
        100, "Whoever says \"SubhanAllahi wa bihamdihi\" one hundred times in the morning and in the evening, no one will bring on the Day of Resurrection anything better, except one who said the same or more. (Narrated by Abu Hurairah)",
        "Sahih Muslim 2692")
    static let tahlil = Dua("La ilaha illallah wahdahu",
        "لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ، وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ",
        "La ilaha illallahu wahdahu la sharika lah, lahul-mulku wa lahul-hamd, wa huwa 'ala kulli shay'in qadir.",
        "There is no god but Allah alone, with no partner. His is the dominion and His is the praise, and He has power over all things.",
        100, "Whoever says it one hundred times a day gets the reward of freeing ten slaves, a hundred good deeds are written for him, a hundred sins are wiped away, and it is a protection for him from Shaytan that day until evening. (Narrated by Abu Hurairah)",
        "Sahih al-Bukhari 6403; Sahih Muslim 2691")
    static let bismillahProtect = Dua("Protection from all harm",
        "بِسْمِ اللَّهِ الَّذِي لَا يَضُرُّ مَعَ اسْمِهِ شَيْءٌ فِي الْأَرْضِ وَلَا فِي السَّمَاءِ وَهُوَ السَّمِيعُ الْعَلِيمُ",
        "Bismillahil-ladhi la yadurru ma'asmihi shay'un fil-ardi wa la fis-sama'i wa huwas-sami'ul-'alim.",
        "In the name of Allah, with whose name nothing on earth or in the heavens can cause harm, and He is the All-Hearing, the All-Knowing.",
        3, "Whoever says it three times in the morning and three times in the evening, nothing will harm him. (Narrated by Uthman ibn Affan)",
        "Sunan Abi Dawud 5088; Jami' at-Tirmidhi 3388 (graded sahih)")
    static let quls = Dua("The three Quls",
        "قُلْ هُوَ اللَّهُ أَحَدٌ ۝ قُلْ أَعُوذُ بِرَبِّ الْفَلَقِ ۝ قُلْ أَعُوذُ بِرَبِّ النَّاسِ",
        "Surah al-Ikhlas, Surah al-Falaq and Surah an-Nas (full surahs shown when opened).",
        "Say: He is Allah, the One · Say: I seek refuge in the Lord of the daybreak · Say: I seek refuge in the Lord of mankind.",
        3, "Recite Qul huwa Allahu ahad and the two Mu'awwidhat three times in the evening and in the morning; they will suffice you against everything. (Narrated by Abdullah ibn Khubayb)",
        "Sunan Abi Dawud 5082; Jami' at-Tirmidhi 3575 (graded sahih)")
    static let kalimat = Dua("Refuge in Allah's perfect words",
        "أَعُوذُ بِكَلِمَاتِ اللَّهِ التَّامَّاتِ مِنْ شَرِّ مَا خَلَقَ",
        "A'udhu bikalimatillahit-tammati min sharri ma khalaq.",
        "I seek refuge in the perfect words of Allah from the evil of what He has created.",
        3, "A man was stung by a scorpion at night. The Prophet ﷺ said: had you said in the evening \"A'udhu bikalimatillahit-tammati min sharri ma khalaq\", it would not have harmed you. (Narrated by Abu Hurairah)",
        "Sahih Muslim 2709")

    static let morning: [Dua] = [istighfar, bismillahProtect, quls, subhan100, tahlil]
    static let evening: [Dua] = [istighfar, kalimat, bismillahProtect, quls, subhan100]

    static let daily: [Dua] = [
        Dua("Before eating", "بِسْمِ اللَّهِ", "Bismillah.", "In the name of Allah.", 1,
            "\"Mention the name of Allah, eat with your right hand, and eat from what is in front of you.\" (Narrated by Umar ibn Abi Salamah)", "Sahih al-Bukhari 5376"),
        Dua("If you forgot Bismillah", "بِسْمِ اللَّهِ أَوَّلَهُ وَآخِرَهُ", "Bismillahi awwalahu wa akhirahu.", "In the name of Allah, at its beginning and its end.", 1,
            "", "Sunan Abi Dawud 3767; Jami' at-Tirmidhi 1858 (graded sahih)"),
        Dua("Before sleeping", "بِاسْمِكَ اللَّهُمَّ أَمُوتُ وَأَحْيَا", "Bismika Allahumma amutu wa ahya.", "In Your name, O Allah, I die and I live.", 1,
            "", "Sahih al-Bukhari 6324"),
        Dua("On waking up", "الْحَمْدُ لِلَّهِ الَّذِي أَحْيَانَا بَعْدَ مَا أَمَاتَنَا وَإِلَيْهِ النُّشُورُ", "Alhamdu lillahil-ladhi ahyana ba'da ma amatana wa ilayhin-nushur.",
            "All praise is for Allah who gave us life after causing us to die, and to Him is the return.", 1, "", "Sahih al-Bukhari 6324"),
        Dua("Entering the toilet", "اللَّهُمَّ إِنِّي أَعُوذُ بِكَ مِنَ الْخُبُثِ وَالْخَبَائِثِ", "Allahumma inni a'udhu bika minal-khubuthi wal-khaba'ith.",
            "O Allah, I seek refuge in You from the male and female devils.", 1, "", "Sahih al-Bukhari 142; Sahih Muslim 375"),
        Dua("Leaving the toilet", "غُفْرَانَكَ", "Ghufranak.", "I ask Your forgiveness.", 1, "", "Sunan Abi Dawud 30; Jami' at-Tirmidhi 7 (graded sahih)"),
        Dua("Leaving home", "بِسْمِ اللَّهِ، تَوَكَّلْتُ عَلَى اللَّهِ، وَلَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ", "Bismillah, tawakkaltu 'alallah, wa la hawla wa la quwwata illa billah.",
            "In the name of Allah, I put my trust in Allah, and there is no power and no strength except with Allah.", 1, "", "Sunan Abi Dawud 5095; Jami' at-Tirmidhi 3426 (graded sahih)"),
        Dua("Entering the masjid", "اللَّهُمَّ افْتَحْ لِي أَبْوَابَ رَحْمَتِكَ", "Allahummaftah li abwaba rahmatik.", "O Allah, open for me the doors of Your mercy.", 1, "", "Sahih Muslim 713"),
        Dua("Leaving the masjid", "اللَّهُمَّ إِنِّي أَسْأَلُكَ مِنْ فَضْلِكَ", "Allahumma inni as'aluka min fadlik.", "O Allah, I ask You of Your bounty.", 1, "", "Sahih Muslim 713"),
        Dua("Travelling (car, plane)", "سُبْحَانَ الَّذِي سَخَّرَ لَنَا هَذَا وَمَا كُنَّا لَهُ مُقْرِنِينَ وَإِنَّا إِلَى رَبِّنَا لَمُنْقَلِبُونَ",
            "Subhanal-ladhi sakhkhara lana hadha wa ma kunna lahu muqrinin, wa inna ila rabbina lamunqalibun.",
            "Glory be to the One who has made this subservient to us, and we could never have done it ourselves, and to our Lord we will surely return.", 1,
            "", "Sahih Muslim 1342 (Qur'an 43:13–14)"),
        Dua("After sneezing", "الْحَمْدُ لِلَّهِ", "Alhamdulillah. (Reply: Yarhamukallah. Then: Yahdikumullahu wa yuslihu balakum.)",
            "All praise is for Allah. (May Allah have mercy on you. / May Allah guide you and set your affairs right.)", 1, "", "Sahih al-Bukhari 6224"),
    ]

    static let important: [Dua] = [
        Dua("The most frequent dua of the Prophet ﷺ", "رَبَّنَا آتِنَا فِي الدُّنْيَا حَسَنَةً وَفِي الْآخِرَةِ حَسَنَةً وَقِنَا عَذَابَ النَّارِ",
            "Rabbana atina fid-dunya hasanatan wa fil-akhirati hasanatan wa qina 'adhaban-nar.",
            "Our Lord, give us good in this world and good in the Hereafter, and protect us from the punishment of the Fire.", 1,
            "Anas said: the supplication the Prophet ﷺ made most often was \"Rabbana atina fid-dunya hasanah...\"", "Sahih al-Bukhari 6389; Sahih Muslim 2690"),
        istighfar,
        Dua("In distress", "لَا إِلَهَ إِلَّا اللَّهُ الْعَظِيمُ الْحَلِيمُ، لَا إِلَهَ إِلَّا اللَّهُ رَبُّ الْعَرْشِ الْعَظِيمِ، لَا إِلَهَ إِلَّا اللَّهُ رَبُّ السَّمَاوَاتِ وَرَبُّ الْأَرْضِ وَرَبُّ الْعَرْشِ الْكَرِيمِ",
            "La ilaha illallahul-'azimul-halim, la ilaha illallahu rabbul-'arshil-'azim, la ilaha illallahu rabbus-samawati wa rabbul-ardi wa rabbul-'arshil-karim.",
            "There is no god but Allah, the Mighty, the Forbearing. There is no god but Allah, Lord of the mighty Throne. There is no god but Allah, Lord of the heavens, Lord of the earth and Lord of the noble Throne.", 1,
            "Ibn Abbas said the Prophet ﷺ used to say this at times of distress.", "Sahih al-Bukhari 6346; Sahih Muslim 2730"),
        Dua("For worry and debt", "اللَّهُمَّ إِنِّي أَعُوذُ بِكَ مِنَ الْهَمِّ وَالْحَزَنِ، وَالْعَجْزِ وَالْكَسَلِ، وَالْبُخْلِ وَالْجُبْنِ، وَضَلَعِ الدَّيْنِ وَغَلَبَةِ الرِّجَالِ",
            "Allahumma inni a'udhu bika minal-hammi wal-hazan, wal-'ajzi wal-kasal, wal-bukhli wal-jubn, wa dala'id-dayni wa ghalabatir-rijal.",
            "O Allah, I seek refuge in You from worry and grief, from weakness and laziness, from miserliness and cowardice, from the burden of debt and from being overpowered by men.", 1,
            "Anas said he often heard the Prophet ﷺ saying this.", "Sahih al-Bukhari 6369"),
        Dua("Guidance and contentment", "اللَّهُمَّ إِنِّي أَسْأَلُكَ الْهُدَى وَالتُّقَى وَالْعَفَافَ وَالْغِنَى",
            "Allahumma inni as'alukal-huda wat-tuqa wal-'afafa wal-ghina.", "O Allah, I ask You for guidance, piety, chastity and self-sufficiency.", 1,
            "Narrated by Abdullah ibn Mas'ud: the Prophet ﷺ used to say this.", "Sahih Muslim 2721"),
        Dua("Before salam: refuge from four things", "اللَّهُمَّ إِنِّي أَعُوذُ بِكَ مِنْ عَذَابِ جَهَنَّمَ، وَمِنْ عَذَابِ الْقَبْرِ، وَمِنْ فِتْنَةِ الْمَحْيَا وَالْمَمَاتِ، وَمِنْ شَرِّ فِتْنَةِ الْمَسِيحِ الدَّجَّالِ",
            "Allahumma inni a'udhu bika min 'adhabi jahannam, wa min 'adhabil-qabr, wa min fitnatil-mahya wal-mamat, wa min sharri fitnatil-masihid-dajjal.",
            "O Allah, I seek refuge in You from the punishment of Hell, from the punishment of the grave, from the trials of life and death, and from the evil of the trial of the False Messiah.", 1,
            "\"When one of you finishes the last tashahhud, let him seek refuge with Allah from four things...\" (Narrated by Abu Hurairah)", "Sahih Muslim 588"),
        Dua("After every prayer", "اللَّهُمَّ أَعِنِّي عَلَى ذِكْرِكَ وَشُكْرِكَ وَحُسْنِ عِبَادَتِكَ",
            "Allahumma a'inni 'ala dhikrika wa shukrika wa husni 'ibadatik.", "O Allah, help me to remember You, to thank You and to worship You well.", 1,
            "The Prophet ﷺ told Mu'adh: \"Do not leave saying this after every prayer.\"", "Sunan Abi Dawud 1522 (graded sahih)"),
        Dua("Dua of Yunus (Dhun-Nun)", "لَا إِلَهَ إِلَّا أَنْتَ سُبْحَانَكَ إِنِّي كُنْتُ مِنَ الظَّالِمِينَ",
            "La ilaha illa anta subhanaka inni kuntu minaz-zalimin.", "There is no god but You, glory be to You; I have been among the wrongdoers.", 1,
            "\"No Muslim ever supplicates with it for anything except that Allah answers him.\" (Narrated by Sa'd ibn Abi Waqqas)", "Jami' at-Tirmidhi 3505 (graded sahih)"),
        Dua("Two words light on the tongue", "سُبْحَانَ اللَّهِ وَبِحَمْدِهِ، سُبْحَانَ اللَّهِ الْعَظِيمِ",
            "SubhanAllahi wa bihamdihi, SubhanAllahil-'azim.", "Glory be to Allah and His is the praise; glory be to Allah, the Almighty.", 1,
            "\"Two words are light on the tongue, heavy on the Scale and beloved to the Most Merciful.\" (Narrated by Abu Hurairah)", "Sahih al-Bukhari 6406; Sahih Muslim 2694"),
        Dua("Allah is sufficient for us", "حَسْبُنَا اللَّهُ وَنِعْمَ الْوَكِيلُ", "Hasbunallahu wa ni'mal-wakil.", "Allah is sufficient for us, and He is the best disposer of affairs.", 1,
            "Ibn Abbas said Ibrahim said it when he was thrown into the fire, and Muhammad ﷺ said it when told that people had gathered against them.", "Sahih al-Bukhari 4563"),
        afuww,
    ]
}
