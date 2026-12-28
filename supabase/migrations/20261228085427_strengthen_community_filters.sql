insert into sisi.filtered_terms(term) values
  ('send me nudes'), ('send your nudes'), ('send naked photos'), ('send nude pics'),
  ('show me your nudes'), ('buy my nudes'), ('pay for sex'), ('sell nudes'),
  ('i will kill you'), ('i’ll kill you'), ('i''ll kill you'), ('go die already'),
  ('i will dox you'), ('leak your address'), ('leak your photos'),
  ('send me your password'), ('send me your verification code'), ('send me your login code'),
  ('free city coins at'), ('free coins here'), ('t.me/'), ('wa.me/'), ('bit.ly/'),
  ('私发裸照'), ('发裸照'), ('给我裸照'), ('买裸照'), ('卖裸照'), ('有偿约炮'),
  ('杀了你'), ('开盒你'), ('曝光你家地址'), ('把验证码发我'), ('把密码发我')
on conflict (term) do nothing;
