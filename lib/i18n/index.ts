import en from "./en.json";
import lv from "./lv.json";
import ru from "./ru.json";

export type Locale = "en" | "lv" | "ru";
export const locales: Locale[] = ["en", "lv", "ru"];
const dictionaries: Record<Locale, Record<string, string>> = { en, lv, ru };

export function t(locale: Locale, key: string): string {
  return dictionaries[locale][key] ?? dictionaries.en[key] ?? key;
}
