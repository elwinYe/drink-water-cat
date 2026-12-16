using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.IO;

sealed class WholeCat:IDisposable {
 public const double End=22.6;
 readonly Bitmap[] cel=new Bitmap[34];
 static void Cut(Bitmap[] result,int index,Bitmap src,int x,int y,int w,int h){
  result[index]=src.Clone(new Rectangle(x,y,w,h),System.Drawing.Imaging.PixelFormat.Format32bppPArgb);
 }
 // Register the original painted forearm at the elbow, in idle atlas pixels.
 readonly Bitmap paw=new Bitmap(110,94);
 readonly Bitmap tongue=new Bitmap(44,40);
 readonly Bitmap seated=new Bitmap(376,406);
 void PrepareGroom(){
  using(var g=Graphics.FromImage(paw))
  using(var p=new GraphicsPath()){
   g.TranslateTransform(-219,-210);
   p.AddBezier(224,240,224,216,249,206,274,216);
   p.AddBezier(274,216,301,224,323,245,321,270);
   p.AddBezier(321,270,318,305,274,315,251,265);
   p.AddBezier(251,265,236,264,224,255,224,240);
   g.SetClip(p);g.DrawImageUnscaled(cel[19],0,0);
  }
  using(var g=Graphics.FromImage(tongue))
  using(var p=new GraphicsPath()){
   p.AddBezier(4,6,11,8,26,7,39,2);
   p.AddBezier(39,2,47,45,4,50,4,6);
   g.SetClip(p);g.DrawImageUnscaled(cel[20],-213,-188);
  }
  using(var g=Graphics.FromImage(seated))
  using(var p=new GraphicsPath()){
   g.DrawImageUnscaled(cel[19],0,0);
   p.AddPolygon(new[]{new Point(200,195),new Point(304,191),new Point(320,266),
     new Point(284,297),new Point(258,281),new Point(231,268),new Point(200,262)});
   g.SetClip(p);g.DrawImageUnscaled(cel[16],0,0);
   g.ResetClip();
   using(var chest=new GraphicsPath()){
    chest.AddPolygon(new[]{new Point(239,255),new Point(268,255),new Point(294,272),
      new Point(316,260),new Point(321,279),new Point(295,315),new Point(250,307)});
    g.SetClip(chest);g.DrawImageUnscaled(cel[21],0,0);
   }
  }
 }
 void Groom(Graphics g,double a){
  var state=g.Save();
  g.TranslateTransform(28,40);g.ScaleTransform(94f/376,101f/406);
  g.DrawImage(seated,0,0,376,406);
  // Two short strokes near the mouth followed by two longer cheek strokes.
  float lift=Smooth((a-1.92)/.42)*(1-Smooth((a-4.94)/.41));
  float turn=Smooth((a-3.32)/.51)*(1-Smooth((a-4.86)/.42));
  float lick=(float)Math.Pow(Math.Sin(Math.PI*2*Clamp01((a-2.34)/1.04)),2);
  float rub=(float)Math.Pow(Math.Sin(Math.PI*2*Clamp01((a-3.79)/1.15)),2);
  if(a>=2.34&&a<4.94){
   var face=g.Save();g.SetClip(new Rectangle(115,105,219,95));
   g.DrawImage(cel[18],0,0,376,406);g.Restore(face);
  }
  var arm=g.Save();
  g.TranslateTransform(288-9*lift+14*turn,266+40*(1-lift)-10*lift-10*lick-15*turn-16*rub);
  g.RotateTransform(-101*(1-lift)+10*lick+turn*48+14*rub);
  g.ScaleTransform(1+.38f*(1-lift),1);
  g.TranslateTransform(-288,-266);
  g.DrawImage(paw,219,210,110,94);
  g.Restore(arm);
  if(lick>.01f)g.DrawImage(tongue,208,181,44,7+33*lick);
  g.Restore(state);
 }
 static double Clamp01(double t){return Math.Max(0,Math.Min(1,t));}
 public WholeCat(string dir){
  using(var p=new Bitmap(Path.Combine(dir,"poses.png"))){
   Cut(cel,0,p,88,10,463,283);Cut(cel,1,p,699,7,479,286);
   Cut(cel,2,p,60,310,509,307);Cut(cel,3,p,674,296,496,319);
   Cut(cel,4,p,94,620,453,316);Cut(cel,5,p,666,642,511,291);
   Cut(cel,6,p,45,943,522,304);
  }
  using(var p=new Bitmap(Path.Combine(dir,"between.png"))){
   Cut(cel,7,p,66,50,422,248);Cut(cel,8,p,549,22,435,283);
   Cut(cel,9,p,1040,6,435,300);Cut(cel,10,p,64,325,430,298);
   Cut(cel,11,p,582,308,360,315);Cut(cel,12,p,1063,327,341,292);
   for(int i=0;i<3;i++)Cut(cel,13+i,p,100+i*480,636,313,350);
  }
  using(var p=new Bitmap(Path.Combine(dir,"idle.png")))
   for(int i=0;i<6;i++)Cut(cel,16+i,p,66+480*(i%3),74+512*(i/3),376,406);
  using(var p=new Bitmap(Path.Combine(dir,"return.png"))){
   Cut(cel,22,p,57,44,369,256);Cut(cel,23,p,474,24,342,286);
   Cut(cel,24,p,958,23,205,282);Cut(cel,25,p,133,330,193,287);
   Cut(cel,26,p,463,336,285,275);Cut(cel,27,p,850,347,355,261);
   Cut(cel,28,p,36,649,358,255);Cut(cel,29,p,445,644,349,264);
   Cut(cel,30,p,849,640,354,269);Cut(cel,31,p,61,931,288,310);
   Cut(cel,32,p,506,930,227,310);Cut(cel,33,p,895,931,307,305);
  }
  PrepareGroom();
 }
 public void Dispose(){seated.Dispose();paw.Dispose();tongue.Dispose();foreach(var image in cel)image.Dispose();}
 static float Smooth(double t){
  float u=(float)Math.Max(0,Math.Min(1,t));return u*u*(3-2*u);
 }
 static int Rise(double t){
  return t<.13?7:t<.46?1:t<.63?8:t<1.30?2:t<1.45?8:t<1.64?3:
   t<1.82?9:t<2.24?4:t<2.42?10:t<2.64?11:t<2.86?12:16;
 }
 static int Lie(double t){
  return t<.15?12:t<.31?11:t<.5?3:t<.71?1:t<.86?7:0;
 }
 static readonly float[] widths={137,137,143,140,135,146,151,137,143,139,135,111,103};
 static readonly float[] heights={85,86,92,91,96,88,95,84,92,94,96,98,96};
 static readonly float[] lefts={2,2,1,1,2,7,40,2,1,2,3,14,20};
 // Follow the paw line around the far side of the bowl, then face the viewer.
 static readonly int[] walk={22,23,24,25,24,26,26,27,29,28,30,27,29,28,30,31,31,32,33,33};
 static readonly float[] walkWidth={139,119,73,71,99,123,123,120,120,96,79,107};
 void ReturnHome(Graphics g,double t){
  double phase=t/.16;
  int j=Math.Min(walk.Length-1,(int)phase),k=walk[j];
  double angle=2*Math.PI*(.105+phase/25);
  float x=91+35*(float)Math.Sin(angle);
  float foot=123+18*(float)Math.Cos(angle);
  float scale=.89f+.11f*(foot-105)/36;
  float bounce=1.35f*(float)Math.Pow(Math.Sin(phase*Math.PI),2);
  float w=walkWidth[k-22]*scale,h=(k==22?96:103)*scale;
  var image=cel[k];
  g.DrawImage(image,new RectangleF(x-w/2,foot-h-bounce,w,h),new RectangleF(0,0,image.Width,image.Height),GraphicsUnit.Pixel);
 }
 double sip;
 public bool Paint(Graphics g,double time,double d,double awake,double rest){
  bool drinking=d<End;
  double t=drinking?d:awake;
  if(d>=18.1&&d<21.3){sip=0;ReturnHome(g,d-18.1);return false;}
  double a=(awake-2.86)%19.7;
  if(!drinking&&rest<0&&awake>=2.86&&a>=1.92&&a<5.35){
   sip=0;Groom(g,a);return false;
  }
  int i=drinking?(d<2.24?Rise(d):d<2.8?5:d<17.8?6:d<18.1?5:
    d<21.56?4:d<21.76?9:d<22?3:d<22.26?1:d<22.46?7:0):
    rest>=0?Lie(rest):awake<2.86?Rise(awake):16;
  float x=i>=13?28:lefts[i],w=i>=13?94:widths[i],h=i>=13?101:heights[i];
  float breath=.5f+.5f*(float)Math.Sin(time*1.92);
  float baseY=141;
  sip=0;
  if(i==5){
   float step=Smooth((d-2.24)/.56);
   x=3+step*37;baseY-=7*step+2*(float)Math.Sin(Math.PI*step);
  }else if(i==6){
   double beat=(d-2.8)%3;
   sip=Math.Pow(Math.Sin(beat*2.65*Math.PI),2)*(1-Smooth((beat-2.48)/.16));
   baseY=134;
   h-=1.4f*(float)sip;
  }else if(i==2){
   float stretch=(float)Math.Sin(Math.PI*(t-.63)/.67);
   h+=2*stretch;w+=2*stretch;
  }else if(i<13)h+=breath*(i==0?2.25f:1.1f);
  var image=cel[i];
  g.DrawImage(image,new RectangleF(x,baseY-h,w,h),new RectangleF(0,0,image.Width,image.Height),GraphicsUnit.Pixel);
  return i==0;
 }
 public void Sip(Graphics g){
  if(sip<.03)return;
  using(var tongue=new SolidBrush(Color.FromArgb(242,131,117)))
  using(var outline=new Pen(Color.FromArgb(175,90,62),.6f)){
   var r=new RectangleF(163.7f,108.1f,6.4f,1+(float)sip*8.3f);
   g.FillEllipse(tongue,r);g.DrawArc(outline,r,0,180);
  }
 }
}






