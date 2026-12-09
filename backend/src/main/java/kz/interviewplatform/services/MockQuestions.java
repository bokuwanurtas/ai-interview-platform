package kz.interviewplatform.services;

import java.util.List;
import java.util.Map;
import kz.interviewplatform.models.QuestionModels.Prompt;
import org.springframework.stereotype.Component;

@Component
public class MockQuestions {
    public static final String VERSION = "mock-v1";

    private static final Map<String, List<Prompt>> FIXTURES = Map.of(
            "ENGLISH", List.of(
                    new Prompt("Describe a typical use case for %s and explain when you would choose it.", "Use cases"),
                    new Prompt("Give an example of a common mistake when using %s. How would you detect it?", "Debugging"),
                    new Prompt("How would you test a small feature built with %s?", "Testing"),
                    new Prompt("What trade-off would you consider when adopting %s in an existing project?", "Trade-offs"),
                    new Prompt("Describe a realistic failure involving %s and how you would recover.", "Recovery")),
            "RUSSIAN", List.of(
                    new Prompt("Опишите типичную задачу для %s. В каком случае вы бы выбрали эту технологию?", "Применение"),
                    new Prompt("Приведите пример частой ошибки при работе с %s. Как бы вы её обнаружили?", "Отладка"),
                    new Prompt("Как бы вы протестировали небольшую функциональность на %s?", "Тестирование"),
                    new Prompt("Какой компромисс вы бы учли при внедрении %s в существующий проект?", "Компромиссы"),
                    new Prompt("Опишите возможный сбой при работе с %s. Как бы вы восстановили систему?", "Восстановление")),
            "KAZAKH", List.of(
                    new Prompt("%s технологиясын қолдануға болатын бір тапсырманы сипаттаңыз. Оны қашан таңдар едіңіз?", "Қолдану"),
                    new Prompt("%s технологиясын қолдануда жиі кездесетін қатеге мысал келтіріңіз. Оны қалай табар едіңіз?", "Қатені табу"),
                    new Prompt("%s арқылы жасалған шағын мүмкіндікті қалай тексерер едіңіз?", "Тестілеу"),
                    new Prompt("%s технологиясын қолданыстағы жобаға енгізгенде қандай ымыраны ескерер едіңіз?", "Ымыралар"),
                    new Prompt("%s қолданылған жүйеде болуы мүмкін бір ақауды сипаттаңыз. Жүйені қалай қалпына келтірер едіңіз?", "Қалпына келтіру")),
            "KAZAKH_RUSSIAN_MIXED", List.of(
                    new Prompt("%s қай тапсырмаға подходит? В каком случае осы технологияны таңдар едіңіз?", "Қолдану"),
                    new Prompt("%s қолданғанда какая ошибка жиі кездеседі? Оны қалай байқар едіңіз?", "Отладка"),
                    new Prompt("%s арқылы шағын функция жаздыңыз. Как бы вы её протестировали?", "Тестілеу"),
                    new Prompt("%s қолданыстағы проектке қосылса, какой компромисс ескересіз?", "Компромиссы"),
                    new Prompt("%s қолданған жүйеде сбой болды. С чего начнёте қалпына келтіру?", "Восстановление")));

    Prompt question(String language, String technology, int ordinal, boolean askForExample) {
        if (askForExample) {
            String text = switch (language) {
                case "ENGLISH" -> "Give a concrete example of using %s and explain the steps you would take.";
                case "KAZAKH" -> "%s технологиясын қолданудың нақты мысалын келтіріп, қадамдарын түсіндіріңіз.";
                case "KAZAKH_RUSSIAN_MIXED" -> "%s бойынша нақты пример келтіріңіз. Какие шаги сделаете?";
                default -> "Приведите конкретный пример работы с %s и объясните свои шаги.";
            };
            return new Prompt(text.formatted(technology), FIXTURES.get(language).get(0).topic());
        }
        var fixture = FIXTURES.get(language).get(ordinal - 1);
        return new Prompt(fixture.text().formatted(technology), fixture.topic());
    }
}
