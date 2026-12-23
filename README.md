# AI Business Automation Platform

AI-платформа оптимизации бизнеса для сервисных компаний. Первый рынок —
клининговые компании Латвии. Владелец видит деньги, потери и AI-рекомендации;
менеджер управляет заявками, заказами и людьми; сотрудник работает из телефона
без WhatsApp.

**Главное правило:** все финансовые цифры считаются только из реальных данных
компании. AI объясняет уже посчитанное и ссылается на данные, цифры не выдумывает.

## Статус

**Модуль 1 (неделя 1):** каркас Next.js, схема базы, авторизация, роли,
изоляция данных компаний (RLS), заглушки экранов владельца/менеджера/сотрудника.

## Стек

Next.js (App Router) + TypeScript + React + Tailwind CSS + Supabase
(PostgreSQL, Auth, Row Level Security). Дальше по плану: OpenAI API,
n8n для внешних сценариев, PWA для сотрудника, деплой на Vercel.

## Как запустить локально

Нужен Node.js 20+.

```bash
npm install
npm run dev
```

Откройте http://localhost:3000. Без ключей Supabase приложение соберётся и
откроется, но вход работать не будет: на странице входа будет подсказка,
что настроить. Это нормально для первого запуска.

Проверка типов и сборки:

```bash
npm run typecheck
npm run build
```

## Как создать бесплатный Supabase и подключить вход

1. Зайдите на https://supabase.com, зарегистрируйтесь (можно через GitHub).
2. **New project**: имя `ai-automation-platform`, регион — **EU (Frankfurt)**
   (данные в ЕС, GDPR), пароль базы сохраните в надёжном месте.
3. В проекте: **Project Settings → API**. Скопируйте `Project URL` и
   `anon public` ключ.
4. В корне проекта: `cp .env.example .env.local` и вставьте значения в
   `NEXT_PUBLIC_SUPABASE_URL` и `NEXT_PUBLIC_SUPABASE_ANON_KEY`.
   Ключ `service_role` в браузер никогда не попадает и в git не коммитится.
5. Примените миграцию: **SQL Editor → New query**, вставьте содержимое
   `supabase/migrations/0001_init.sql`, нажмите **Run**.
   (Или через Supabase CLI: `supabase link` + `supabase db push`.)
6. Создайте первого пользователя: **Authentication → Users → Add user**
   (email + пароль владельца). Скопируйте его UUID.
7. В SQL Editor создайте компанию и профиль владельца (пример в конце
   файла миграции):

   ```sql
   insert into public.companies (name) values ('Demo Cleaning SIA')
   returning id;

   insert into public.profiles (id, company_id, role, full_name, email)
   values ('<uuid пользователя>', '<uuid компании>', 'owner', 'Имя', 'email@example.com');
   ```

8. `npm run dev`, войдите на `/login` — попадёте на дашборд владельца.
   Роли `manager` и `employee` создаются так же, с той же компанией.

## Как создать бесплатный Vercel (деплой, позже)

1. https://vercel.com → регистрация через GitHub.
2. **Add New → Project** → выберите репозиторий этого проекта.
3. В **Environment Variables** добавьте те же переменные, что в `.env.local`.
4. **Deploy**. Дальше каждый push в `main` будет деплоиться автоматически.

Деплой делаем, когда будет что показывать пилотному клиенту (неделя 8 по плану),
раньше он не нужен.

## GitHub

Проект готов к первому коммиту: `.gitignore` уже исключает `node_modules`,
`.next` и все `.env*` файлы с секретами.

```bash
git init
git add .
git commit -m "Module 1: Next.js skeleton, Supabase schema with RLS, auth and roles"
git branch -M main
git remote add origin https://github.com/<ваш-логин>/ai-automation-platform.git
git push -u origin main
```

Репозиторий создайте на github.com (**New repository**, имя
`ai-automation-platform`, без README — он уже есть здесь).

## Структура проекта

```
app/
  (auth)/login          вход
  (owner)/dashboard     дашборд владельца (заглушка, модуль 2)
  (owner)/finance       финансы (неделя 5)
  (owner)/guardian      AI Business Guardian (неделя 6)
  (manager)/manager     рабочее место менеджера (недели 2-3)
  (employee)/today      задания сотрудника, мобильный PWA (неделя 4)
  home/                 редирект по роли после входа
  api/                  вебхуки и интеграции (неделя 7)
components/             ui, dashboard, forms, tables
lib/
  supabase/             клиенты (browser/server), проверка конфигурации
  auth/                 профиль, роли, защита маршрутов
  finance/              расчёты прибыли и потерь (неделя 5)
  ai/                   Guardian, классификация лидов (неделя 6)
  automations/          движок автоматизаций (неделя 6)
  integrations/         адаптеры: email, календарь, таблицы, CRM (неделя 7)
  i18n/                 en / lv / ru
supabase/migrations/    схема базы и RLS-политики
tests/                  тесты расчётов, прав и изоляции компаний
middleware.ts           обновление сессии и защита маршрутов
```

## Безопасность (уже в модуле 1)

- Роли: `platform_admin` / `owner` / `manager` / `employee`.
- Каждая таблица бизнеса содержит `company_id`; RLS включён на всех таблицах.
  Пользователь компании A не может прочитать данные компании B даже прямым запросом.
- Сотрудник видит только свои назначенные выезды, задачи и отчёты; к заявкам,
  деньгам и автоматизациям доступа нет.
- Журнал аудита append-only: записи нельзя изменить или удалить через API.
- Секреты только в переменных окружения, никогда в коде и браузере.

## Что дальше по неделям

| Неделя | Результат |
|---|---|
| 1 | ✅ Каркас, схема БД, авторизация, роли, RLS |
| 2 | Dashboard владельца, клиенты, заявки |
| 3 | Заказы, расписание, сотрудники |
| 4 | PWA сотрудника: задания, чеклисты, фото, отчёты |
| 5 | Финансовые расчёты: прибыль, потери, прибыльность заказа |
| 6 | AI Guardian + автоматизации с одобрением человеком |
| 7 | Интеграции, безопасность, тесты, фиксы |
| 8 | Пилот: деплой, документация, демо-данные |

Каждая неделя заканчивается работающим модулем и проверкой сценария целиком,
а не «кодом в процессе». Ничего не называем готовым без проверки.
