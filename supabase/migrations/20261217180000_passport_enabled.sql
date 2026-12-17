-- Onda 1. O passaporte fica ligado com os marcos já gravados
-- (5 salas = 500 pts, 10 = 1.000, 25 = 3.000, casa completa = 300).
-- Não altera esses valores. A tela continua lendo a flag do banco.

update public.referral_program_settings
set passport_enabled = true
where id = 1
  and passport_enabled = false;
