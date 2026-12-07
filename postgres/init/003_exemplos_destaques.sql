INSERT INTO app_content (id, title, description, category) VALUES
    ('11111111-1111-4111-8111-111111111111', 'Conheça o curso de DSM',
     'Desenvolvimento de Software Multiplataforma: web, mobile, nuvem e dados.', 'curso'),
    ('22222222-2222-4222-8222-222222222222', 'Vestibular Fatec',
     'Acompanhe o calendário do processo seletivo e saiba como se inscrever.', 'noticia'),
    ('33333333-3333-4333-8333-333333333333', 'Projetos dos alunos',
     'Veja o que as turmas estão construindo ao longo dos semestres.', 'projeto'),
    ('44444444-4444-4444-8444-444444444444', 'Eventos na Fatec',
     'Palestras, oficinas e semanas de tecnologia abertas à comunidade.', 'evento')
ON CONFLICT (id) DO NOTHING;
