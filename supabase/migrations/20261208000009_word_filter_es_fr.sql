-- Word filter: Spanish and French words, now that the app speaks both.
-- Same rules as the Italian and English lists (20261207000004_notebook.sql):
-- lower case a-z only; accents are stripped by find_banned_word before matching.
--
-- Left out on purpose, because each is a cooking or everyday word in one of
-- the four languages: con, cono, concha, coger, polla, hostia, chatte, bite,
-- cul, bordel, negro, batard, panchito (fried peanuts in Spain), mamon
-- (papaya; a cake), verga (an Italian word and surname), marica (an Italian
-- first name), nique (pique-nique splits into pique + nique). merde is already
-- listed for Italian.

insert into private.banned_words (word) values
  -- Spanish
  ('mierda'), ('mierdas'),
  ('joder'), ('jodido'), ('jodida'), ('jodidos'), ('jodidas'),
  ('gilipollas'),
  ('cabron'), ('cabrona'), ('cabrones'),
  ('cojones'),
  ('puta'), ('putas'), ('puto'), ('putos'), ('putada'), ('hijoputa'),
  ('maricon'), ('maricones'),
  ('pendejo'), ('pendeja'), ('pendejos'),
  ('chingar'), ('chingada'), ('chingado'),
  ('follar'),
  ('zorra'), ('zorras'),
  ('culero'), ('culeros'),
  ('puneta'), ('punetas'), ('joto'), ('jotos'),
  ('sudaca'), ('sudacas'), ('negrata'), ('negratas'),
  -- French
  ('putain'), ('pute'), ('putes'),
  ('salope'), ('salopes'), ('salaud'), ('salauds'),
  ('connard'), ('connards'), ('connasse'), ('connasses'), ('conne'), ('connes'),
  ('enfoire'), ('enfoires'), ('petasse'), ('petasses'), ('chier'),
  ('encule'), ('encules'), ('enculer'),
  ('niquer'), ('foutre'), ('merdique'),
  ('couille'), ('couilles'),
  ('pede'), ('pedes'), ('tapette'), ('tapettes'),
  ('bougnoule'), ('bougnoules'), ('youpin'), ('youpins'), ('bicot'), ('bicots')
on conflict do nothing;
