import { app, ipcMain } from "electron";

import { TESSERA_LANGUAGE_GET, TESSERA_LANGUAGE_SET } from "../../shared/tessera";
import type { Language, LanguageChoice, LanguageState } from "../../shared/tessera";
import { Preference } from "../database";

// Язык окна Slate. Свой ключ: `language` upstream — en/zh/fa/ru для «Для опытных» и трея.

function parseChoice(value: unknown): LanguageChoice {
  if (value !== "system" && value !== "ru" && value !== "uk") {
    throw new Error("invalid language");
  }
  return value;
}

const choicePreference = new Preference<LanguageChoice>("tessera_language", "system", parseChoice);

/** Первый из русского и украинского в списке языков Windows, иначе русский — английского у Slate нет. */
function systemLanguage(): Language {
  for (const tag of app.getPreferredSystemLanguages()) {
    const primary = tag.toLowerCase().split("-")[0];
    if (primary === "ru" || primary === "uk") {
      return primary;
    }
  }
  return "ru";
}

function languageState(): LanguageState {
  const choice = choicePreference.get();
  const system = systemLanguage();
  return { choice, language: choice === "system" ? system : choice, system };
}

export function registerLanguage() {
  // Синхронно: строки окна считаются при загрузке модулей, до первого кадра.
  ipcMain.on(TESSERA_LANGUAGE_GET, (event) => {
    event.returnValue = languageState();
  });
  ipcMain.handle(TESSERA_LANGUAGE_SET, (_event, choice: unknown) => {
    const parsed = parseChoice(choice);
    choicePreference.set(parsed === "system" ? null : parsed);
  });
}
