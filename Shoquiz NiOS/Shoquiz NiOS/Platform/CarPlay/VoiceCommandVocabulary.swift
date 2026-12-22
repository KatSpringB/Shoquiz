//
//  VoiceCommandVocabulary.swift
//  VoiceCommandVocabulary
//
//  Created by kat on 11/25/26.
//


import Foundation

enum VoiceCommandVocabulary {
    struct Words {
        let repeatPhrases: Set<String>
        let skipPhrases: Set<String>
        let stopPhrases: Set<String>
        let optionWords: [String]
        let ordinals: [[String]]   // index 0...3 = first...fourth
        let numbers: [String]      // index 0...3 = one...four

        init(repeatPhrases: [String], skipPhrases: [String], stopPhrases: [String],
             optionWords: [String], ordinals: [[String]], numbers: [String]) {
            let n = CarPlayQuizQuestion.normalize
            self.repeatPhrases = Set(repeatPhrases.map(n))
            self.skipPhrases = Set(skipPhrases.map(n))
            self.stopPhrases = Set(stopPhrases.map(n))
            self.optionWords = optionWords.map(n)
            self.ordinals = ordinals.map { $0.map(n) }
            self.numbers = numbers.map(n)
        }
    }

    static var current: Words {
        var code = Locale.current.languageCode ?? "en"
        if code == "iw" { code = "he" }
        return table[code] ?? table["en"]!
    }
    
    private static let table: [String: Words] = [
        "en": Words(
            repeatPhrases: ["repeat", "again", "say again", "repeat that", "one more time"],
            skipPhrases: ["skip", "pass", "next", "skip this"],
            stopPhrases: ["stop", "stop quiz", "end quiz", "quit", "cancel quiz"],
            optionWords: ["option", "choice"],
            ordinals: [["first"], ["second"], ["third"], ["fourth"]],
            numbers: ["one", "two", "three", "four"]),
        "es": Words(
            repeatPhrases: ["repetir", "repite", "repítelo", "otra vez", "de nuevo", "una vez más", "repetir pregunta"],
            skipPhrases: ["omitir", "omite", "saltar", "salta", "pasar", "pasa", "siguiente", "omitir esta"],
            stopPhrases: ["detener", "detén", "para", "parar", "terminar", "salir", "detener cuestionario", "terminar cuestionario", "cancelar cuestionario"],
            optionWords: ["opción", "opcion"],
            ordinals: [["primera", "primero"], ["segunda", "segundo"], ["tercera", "tercero"], ["cuarta", "cuarto"]],
            numbers: ["uno", "dos", "tres", "cuatro"]),
        "fr": Words(
            repeatPhrases: ["répéter", "répète", "répétez", "encore", "encore une fois", "une fois de plus", "répéter la question"],
            skipPhrases: ["passer", "passe", "passez", "sauter", "suivante", "suivant", "passer la question"],
            stopPhrases: ["arrêter", "arrête", "arrêtez", "stop", "terminer", "quitter", "arrêter le quiz", "terminer le quiz", "annuler le quiz"],
            optionWords: ["option", "choix"],
            ordinals: [["première", "premier"], ["deuxième", "seconde", "second"], ["troisième"], ["quatrième"]],
            numbers: ["un", "deux", "trois", "quatre"]),
        "he": Words(
            repeatPhrases: ["חזור", "חזרה", "תחזור", "שוב", "עוד פעם", "תחזור על השאלה"],
            skipPhrases: ["דלג", "תדלג", "דלגו", "הבא", "הבאה", "עבור"],
            stopPhrases: ["עצור", "תעצור", "עצרו", "הפסק", "סיים", "סיום", "צא", "עצור חידון", "סיים חידון"],
            optionWords: ["אפשרות"],
            ordinals: [["ראשונה", "ראשון"], ["שנייה", "שני"], ["שלישית", "שלישי"], ["רביעית", "רביעי"]],
            numbers: ["אחת", "שתיים", "שלוש", "ארבע"]),
        "ja": Words(
            repeatPhrases: ["くりかえし", "繰り返し", "繰り返して", "もう一度", "もう一回", "もう1回", "リピート"],
            skipPhrases: ["スキップ", "すきっぷ", "パス", "次", "つぎ", "次へ"],
            stopPhrases: ["ストップ", "すとっぷ", "やめる", "やめて", "中止", "終了", "クイズ終了", "クイズを終了"],
            optionWords: ["選択肢", "オプション"],
            ordinals: [["最初", "1つ目", "一つ目"], ["2つ目", "二つ目"], ["3つ目", "三つ目"], ["4つ目", "四つ目"]],
            numbers: ["1番", "2番", "3番", "4番"])
    ]
}
