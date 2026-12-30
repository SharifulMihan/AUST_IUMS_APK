import { staticFile } from 'remotion';

export const featuredStudentPortrait = '20850363';
export const classmatePortraits = [
  '18165008',
  '10919461',
  '31215268',
  '18165006',
  '27039505',
  '36822253',
  '17674678',
  '34769107',
  featuredStudentPortrait,
  '33261951',
];

export const portraitSource = (id: string) => staticFile(`assets/portraits/${id}.jpg`);
