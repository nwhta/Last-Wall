# Временные иконки навыков вылазки: цветной значок с тёмной обводкой и бликом + крупный знак. 256×256.
import cairocffi as C, math, os
O='/home/claude/Last-Wall/assets/ui/skills/'; os.makedirs(O,exist_ok=True); P=math.pi
def h(c,k=1.0): return tuple(min(1,int(c[i:i+2],16)/255*k) for i in(0,2,4))
class I:
    def __init__(s,bg):
        s.s=C.ImageSurface(C.FORMAT_ARGB32,256,256); s.c=c=C.Context(s.s); c.set_line_join(C.LINE_JOIN_ROUND); c.set_line_cap(C.LINE_CAP_ROUND)
        def rr(m,r):
            c.new_path(); c.arc(256-m-r,m+r,r,-P/2,0); c.arc(256-m-r,256-m-r,r,0,P/2); c.arc(m+r,256-m-r,r,P/2,P); c.arc(m+r,m+r,r,P,1.5*P); c.close_path()
        rr(8,54); c.set_source_rgb(.05,.05,.08); c.fill(); g=C.LinearGradient(0,16,0,240); g.add_color_stop_rgb(0,*h(bg,1.25)); g.add_color_stop_rgb(1,*h(bg,.55)); rr(20,44); c.set_source(g); c.fill()
        g=C.RadialGradient(128,120,10,128,128,120); g.add_color_stop_rgba(0,1,1,1,.38); g.add_color_stop_rgba(1,1,1,1,0); rr(20,44); c.set_source(g); c.fill()
        rr(26,38); c.save(); c.clip(); c.rectangle(0,20,256,54); c.set_source_rgba(1,1,1,.16); c.fill(); c.restore(); c.new_path()
    def fs(s,col,w=9):   # залить с тёмной обводкой
        c=s.c; c.set_source_rgb(.06,.05,.08); c.set_line_width(w*2); c.stroke_preserve(); g=C.LinearGradient(0,50,0,210); g.add_color_stop_rgb(0,*h(col,1.18)); g.add_color_stop_rgb(1,*h(col,.72)); c.set_source(g); c.fill(); return s
    def poly(s,p,col,w=9):
        s.c.new_path(); [s.c.line_to(*q) for q in p]; s.c.close_path(); return s.fs(col,w)
    def circ(s,x,y,r,col,w=9): s.c.new_path(); s.c.arc(x,y,r,0,2*P); return s.fs(col,w)
    def line(s,p,col,t=14,o=8):
        c=s.c
        for q,wd,cc in((p,t+o*2,(.06,.05,.08)),(p,t,h(col))): c.new_path(); [c.line_to(*v) for v in q]; c.set_source_rgb(*cc); c.set_line_width(wd); c.stroke()
        return s
    def at(s,x,y,a=0,k=1.0): s.c.save(); s.c.translate(x,y); s.c.rotate(math.radians(a)); s.c.scale(k,k); return s
    def end(s): s.c.restore(); return s
    def bullet(s,x,y,a=0,k=1.0,col='ffc845',tip='e08a2c'):
        s.at(x,y,a,k); c=s.c; c.new_path(); c.move_to(-20,50); c.line_to(-20,-8); c.curve_to(-20,-40,-6,-58,0,-66); c.curve_to(6,-58,20,-40,20,-8); c.line_to(20,50); c.close_path(); s.fs(tip)
        c.rectangle(-20,-2,40,52); c.set_source_rgb(*h(col)); c.fill(); c.rectangle(-20,-2,40,6); c.rectangle(-20,38,40,5); c.set_source_rgb(*h(col,.6)); c.fill(); c.rectangle(-13,-34,6,80); c.set_source_rgba(1,1,1,.5); c.fill(); return s.end()
    def heart(s,x,y,k,col='f0283a',w=9):
        c=s.c; c.new_path(); [c.line_to(x+16*math.sin(t)**3*k,y-(13*math.cos(t)-5*math.cos(2*t)-2*math.cos(3*t)-math.cos(4*t))*k) for t in [i*2*P/60 for i in range(60)]]; c.close_path(); s.fs(col,w); c.save(); c.translate(x-7*k,y-6*k); c.rotate(-.7); c.scale(4*k,2.2*k); c.arc(0,0,1,0,2*P); c.restore(); c.set_source_rgba(1,1,1,.6); c.fill(); return s
    def cross(s,x,y,r,col='ffffff',w=9): a=r*.36; return s.poly([(x-a,y-r),(x+a,y-r),(x+a,y-a),(x+r,y-a),(x+r,y+a),(x+a,y+a),(x+a,y+r),(x-a,y+r),(x-a,y+a),(x-r,y+a),(x-r,y-a),(x-a,y-a)],col,w)
    def bolt(s,x,y,k,col='ffe34d'): return s.poly([(x+a*k,y+b*k) for a,b in((10,-70),(-38,10),(-6,10),(-16,70),(38,-18),(6,-18))],col)
    def star(s,x,y,r,r2,n,col,a0=0,w=9): return s.poly([(x+(r if i%2==0 else r2)*math.sin(a0+i*P/n),y-(r if i%2==0 else r2)*math.cos(a0+i*P/n)) for i in range(2*n)],col,w)
    def flame(s,x,y,k,col='ff7a1c',col2='ffd23f'):
        for kk,cc,w in((k,col,9),(k*.52,col2,0.1)):
            c=s.c; dy=26*(k-kk); c.new_path(); c.move_to(x,y+dy+62*kk); c.curve_to(x-62*kk,y+dy+60*kk,x-52*kk,y+dy-6*kk,x-22*kk,y+dy-24*kk); c.curve_to(x-22*kk,y+dy-2*kk,x-8*kk,y+dy-2*kk,x-8*kk,y+dy-70*kk); c.curve_to(x+36*kk,y+dy-40*kk,x+66*kk,y+dy+54*kk,x,y+dy+62*kk); s.fs(cc,w)
        return s
    def skull(s,x,y,k,col='f2ead8'):
        c=s.c; c.new_path(); c.arc(x,y-10*k,46*k,.75*P,.25*P); c.line_to(x+24*k,y+48*k); c.line_to(x-24*k,y+48*k); c.close_path(); s.fs(col)
        for e in(-1,1): c.arc(x+e*19*k,y-2*k,12*k,0,2*P); c.set_source_rgb(.08,.06,.1); c.fill()
        c.move_to(x,y+10*k); c.line_to(x-6*k,y+22*k); c.line_to(x+6*k,y+22*k); c.fill()
        for i in(-1,0,1): c.rectangle(x+i*12*k-1.5*k,y+32*k,3*k,16*k); c.fill()
        return s
    def shield(s,x,y,k,col): 
        c=s.c; c.new_path(); c.move_to(x,y-70*k); c.curve_to(x+20*k,y-54*k,x+44*k,y-50*k,x+58*k,y-50*k); c.curve_to(x+60*k,y+20*k,x+34*k,y+54*k,x,y+74*k); c.curve_to(x-34*k,y+54*k,x-60*k,y+20*k,x-58*k,y-50*k); c.curve_to(x-44*k,y-50*k,x-20*k,y-54*k,x,y-70*k); return s.fs(col)
    def arrow(s,p,q,col,t=16): 
        a=math.atan2(q[1]-p[1],q[0]-p[0]); s.line([p,q],col,t); return s.poly([(q[0]+30*math.cos(a+d)*r,q[1]+30*math.sin(a+d)*r) for d,r in((0,1),(2.4,1),(-2.4,1))],col,7)
    def flake(s,x,y,r,col='d8f4ff'):
        for i in range(3):
            a=i*P/3; d=(math.cos(a)*r,math.sin(a)*r); s.line([(x-d[0],y-d[1]),(x+d[0],y+d[1])],col,10,6)
        for i in range(6):
            a=i*P/3; m=(x+math.cos(a)*r*.62,y+math.sin(a)*r*.62)
            for e in(-.8,.8): s.line([m,(m[0]+math.cos(a+e)*r*.34,m[1]+math.sin(a+e)*r*.34)],col,7,0)
        return s
    def boot(s,x,y,k,col='8a5a34'): 
        c=s.c; c.new_path(); [c.line_to(x+a*k,y+b*k) for a,b in((-34,-62),(14,-62),(16,4),(56,18),(62,44),(-36,44))]; c.close_path(); s.fs(col); c.rectangle(x-38*k,y+42*k,102*k,14*k); s.fs('2a2622',5); return s
    def saw(s,x,y,r,col='cfd6e2'): s.star(x,y,r,r*.78,12,col,0,8); return s.circ(x,y,r*.28,'5a6070',5)
    def save(s,n): s.s.write_to_png(O+n+'.png')
R='c92a2a'; Y='d99a1b'; B='2c86d8'; G='3f9a3a'; V='7a3fc4'; S='6d7686'; T='1fa3a8'; N='d8651a'; K='8b1230'
I(R).bullet(128,132,18,1.35).save('damage')
i=I(Y); [i.bullet(76+k*52,136-k*8,24,.92) for k in range(3)]; i.save('rate')
I(B).line([(38,92),(78,92)],'ffffff',9,5).line([(30,126),(72,126)],'ffffff',9,5).line([(42,160),(80,160)],'ffffff',9,5).boot(142,132,1.15).save('speed')
I(B).shield(128,130,1.15,'5a6b4a').heart(128,130,2.5,'4aa3ff',7).save('maxhp')
I(N).skull(128,134,1.1).line([(128,30),(128,66)],'ff4040',9,5).line([(128,196),(128,228)],'ff4040',9,5).line([(30,128),(62,128)],'ff4040',9,5).line([(196,128),(228,128)],'ff4040',9,5).save('crit')
I(Y).bullet(92,130,0,1.2).bullet(164,130,0,1.2).save('multishot')
I(Y).bullet(66,146,-42,.95).bullet(190,146,42,.95).bullet(128,118,0,1.0).save('side')
I(S).circ(78,142,34,'7fae5a').circ(180,142,34,'7fae5a').line([(30,142),(206,142)],'ffd23f',10,7).bullet(204,142,90,.62).save('pierce')
I(S).poly([(196,40),(222,40),(222,216),(196,216)],'9aa2b0').arrow((48,62),(184,128),'ffd23f',12).arrow((184,134),(70,204),'ffd23f',12).save('ricochet')
I(N).flame(118,150,1.1).bullet(150,112,32,1.0).save('fire')
i=I(G); i.circ(124,150,54,'5d7a3a'); i.poly([(106,72),(142,72),(142,102),(106,102)],'8b8f98',7); i.line([(142,80),(186,96),(190,140)],'c9ced8',10,6); i.c.new_path(); i.c.arc(176,58,16,0,2*P); i.c.set_source_rgb(1,.85,.3); i.c.set_line_width(9); i.c.stroke(); i.save('grenade')
i=I(T); i.line([(72,92),(184,164)],'6b7280',12).line([(184,92),(72,164)],'6b7280',12); [i.circ(x,y,27,'e2752a',7) for x in(66,190) for y in(88,168)]; i.circ(128,128,32,'434a57').circ(128,128,12,'ff4040',4).save('drone')
i=I(K); i.c.new_path(); i.c.move_to(118,46); i.c.curve_to(168,110,184,140,176,172); i.c.curve_to(166,216,70,216,60,172); i.c.curve_to(52,140,68,110,118,46); i.fs('e0182c'); i.cross(178,86,30,'ffffff',6).save('vampire')
I('3a8fd0').flake(128,128,82).save('ice')
I('2b4fc0').skull(66,166,.62).skull(190,166,.62).bolt(128,112,1.1).save('shock')
I(B).shield(128,130,1.3,'59c8ff').shield(128,130,.86,'a9e6ff').save('shield')
i=I('6b6a34'); [i.line([(128+58*math.cos(a),140+58*math.sin(a)),(128+80*math.cos(a),140+80*math.sin(a))],'5a5f50',14) for a in [k*P/4 for k in range(8)]]; i.circ(128,140,58,'6f7a4a').circ(128,140,22,'ff3b30',6).save('mine')
I(R).skull(128,168,.85).at(128,84,-28).line([(-70,26),(56,-12)],'8a5a34',14).poly([(38,-52),(92,-34),(84,30),(48,16)],'cfd6e2').end().save('execute')
i=I('c9ccd2'); i.poly([(48,86),(208,86),(208,204),(48,204)],'ffffff').line([(98,82),(98,58),(158,58),(158,82)],'8b8f98',11,6); i.cross(128,146,40,'e0242f',5).save('medkit')
i=I(V); [i.line([(150+k*26,128-34-k*14),(166+k*28,128),(150+k*26,128+34+k*14)],'e3c8ff',10,6) for k in range(3)]; i.poly([(40,104),(118,92),(140,112),(140,152),(118,170),(40,158)],'f0c090'); [i.line([(118,106+k*18),(138,108+k*17)],'b07c50',3,0) for k in range(3)]; i.save('push')
I(R).flame(128,120,1.45,'ff5a1c','ffb03a').poly([(62,120),(116,146),(70,158)],'fff3c0',7).poly([(194,120),(140,146),(186,158)],'fff3c0',7).save('rage')
i=I(S); i.poly([(62,56),(194,56),(208,128),(194,204),(62,204),(48,128)],'aab2c0'); [i.circ(x,y,9,'5a6070',3) for x in(78,178) for y in(76,184)]; i.line([(96,110),(152,152)],'5a6070',5,0).line([(120,98),(170,128)],'5a6070',5,0).save('armor')
i=I(V); i.star(128,132,84,38,5,'ffd23f').circ(66,70,14,'9ad0ff',5).circ(196,74,11,'9ad0ff',5).circ(200,190,14,'9ad0ff',5).save('magnet')
i=I(T); [i.line([(34,y),(84-abs(y-128)*.2,y)],'e8ffff',9,5) for y in(92,128,164)]; i.bolt(150,128,1.25).save('dash')
I(G).bullet(128,124,0,1.3,'9be04a','4f9a2a').circ(76,182,15,'b8f55a',5).circ(186,188,20,'b8f55a',5).circ(190,96,11,'b8f55a',4).save('poison')
I(N).star(128,128,96,52,9,'ffb52e').star(128,128,58,30,9,'fff0a0',.2,4).bullet(128,130,30,.85).save('burst')
i=I(G); [i.circ(128+36*math.cos(a),114+36*math.sin(a),32,'6fd34a',7) for a in(P/4,3*P/4,5*P/4,7*P/4)]; i.line([(128,120),(140,170),(166,210)],'3f8a2a',11,6).save('luck')
i=I(Y); i.at(128,128,45).poly([(-26,-62),(26,-62),(26,44),(-26,44)],'dff2ff').poly([(-20,-14),(20,-14),(20,38),(-20,38)],'ffd23f',1).line([(0,48),(0,92)],'cfd6e2',7,5).line([(0,-66),(0,-94)],'8b8f98',10,6).line([(-24,-96),(24,-96)],'8b8f98',12,6).end().save('second')
i=I('b9b2a4'); i.circ(118,128,66,'fbf6ea'); i.c.arc(118,128,26,0,2*P); i.c.set_source_rgb(.55,.5,.45); i.c.fill(); i.poly([(118,170),(206,170),(214,198),(112,194)],'fbf6ea'); i.cross(170,182,13,'e0242f',2).save('bandage')
i=I(K); i.line([(128,196),(128,216),(176,226)],'e0e6f0',7,5).poly([(76,44),(180,44),(180,160),(150,196),(106,196),(76,160)],'f3f5fa').poly([(88,92),(168,92),(168,156),(144,184),(112,184),(88,156)],'d3182c',1); i.cross(128,134,20,'ffffff',2).save('transfusion')
i=I(G); i.heart(128,124,5.2); i.line([(110,72),(134,104),(116,132),(142,166)],'8effa0',7,4); [i.line([(x-13,y+3),(x+13,y-3)],'2b1a1a',5,0) for x,y in((122,88),(125,118),(129,150))]; i.save('regen')
I(N).flame(74,176,.62).flame(128,150,.8).flame(190,108,1.0).save('trail')
I(S).saw(94,100,58).saw(170,168,50).star(196,72,24,9,4,'ffd23f',0,5).save('saw')
i=I('2f7fc9'); [i.c.new_path() or i.c.arc(128,128,r,0,2*P) or i.c.set_source_rgba(.8,.96,1,a) or i.c.set_line_width(10) or i.c.stroke() for r,a in((92,.55),(70,.8))]; i.flake(128,128,46).save('frost')
I(Y).bullet(142,96,40,.85).arrow((140,150),(56,206),'ff6b3a',15).save('back')
i=I('8a7a3a'); i.line([(128,120),(128,222)],'7a5030',12,6).line([(54,138),(202,138)],'e3bf62',20,7).poly([(92,114),(164,114),(156,186),(100,186)],'e3bf62').circ(128,84,30,'f0d58a',7); i.c.new_path(); i.c.arc(128,78,42,P,2*P); i.c.close_path(); i.fs('5d7a3a',7); i.save('decoy')
# сердца и крышки
os.makedirs(O+'../hearts',exist_ok=True); os.makedirs(O+'../drops',exist_ok=True)
def clear(size=128): x=I.__new__(I); x.s=C.ImageSurface(C.FORMAT_ARGB32,size,size); x.c=C.Context(x.s); x.c.set_line_join(C.LINE_JOIN_ROUND); x.c.set_line_cap(C.LINE_CAP_ROUND); return x
for n,c in(('full','f3202f'),('blue','3d9bff')): x=clear(); x.heart(64,60,3.35,c,5); x.s.write_to_png(O+'../hearts/%s.png'%n)
x=clear(); c=x.c; [c.line_to(64+16*math.sin(t)**3*3.35,60-(13*math.cos(t)-5*math.cos(2*t)-2*math.cos(3*t)-math.cos(4*t))*3.35) for t in [i*2*P/60 for i in range(60)]]; c.close_path(); x.fs('3a3440',5); c.set_source_rgb(.1,.08,.12); c.set_line_width(4); [c.line_to(*p) for p in((60,30),(70,50),(58,66),(68,92))]; c.stroke(); x.s.write_to_png(O+'../hearts/empty.png')
x=clear(); x.heart(64,60,3.35,'f3202f',5); x.s.write_to_png(O+'../drops/heart.png')
x=clear(); [x.star(a,b,30,25,14,cc,0,5).circ(a,b,17,cc2,2) for a,b,cc,cc2 in((44,48,'c9343a','e8e0d0'),(84,56,'c9a044','f0e6c8'),(60,86,'5a7fae','e8eef8'))]; x.s.write_to_png(O+'../drops/caps.png')
