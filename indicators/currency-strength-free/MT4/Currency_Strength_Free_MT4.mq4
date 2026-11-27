// Currency Strength Free MT4 - standalone community source
// Copyright (c) 2026 fxliner. MIT License.
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"),
// to deal in the Software without restriction, including without limitation
// the rights to use, copy, modify, merge, publish, distribute, sublicense,
// and/or sell copies of the Software, and to permit persons to whom the
// Software is furnished to do so, subject to this notice being retained.
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND.

#property copyright "fxliner"
#property version "1.00"
#property description "Stand-alone relative currency strength and 28-FX-pair ranking."
#property description "Uses completed candles. Rankings are descriptive, not trade signals."
#property indicator_chart_window
#property indicator_buffers 8
#property strict

input group "Free currency strength scanner"
input ENUM_TIMEFRAMES InpTimeframe=PERIOD_H1;
input int InpLookbackBars=12;
input int InpMinimumPairs=20;
input string InpPreferredSuffix="";
input int InpRefreshSeconds=8;
input int InpMaxQuoteAgeSeconds=180;

double bEUR[],bUSD[],bGBP[],bJPY[],bCHF[],bAUD[],bCAD[],bNZD[];
string gCodes[8]={"EUR","USD","GBP","JPY","CHF","AUD","CAD","NZD"};
string gPairCodes[28],gSymbols[28];
int gBase[28],gQuote[28],gCoverage[8],gAvailable=0,gReady=0,gStale=0;
double gStrength[8],gMom[28],gDiff[28];
bool gValid[28];
color gCurrencyColors[8]={C'69,208,240',C'154,135,250',C'253,191,89',
 C'249,119,149',C'65,215,179',C'94,156,245',C'213,145,249',C'219,214,96'};
string gPrefix="";
int gPage=0;
datetime gAnchor=0;
ulong gLastUpdate=0;
bool gHasSnapshot=false;
bool gSmallMode=false;

double Limit(double v,double lo,double hi){return MathMax(lo,MathMin(hi,v));}
int CurrencyIndex(string code)
{
 for(int i=0;i<8;i++) if(gCodes[i]==code) return i;
 return -1;
}
void SetupPairs()
{
 string codes[28]={
 "EURUSD","GBPUSD","USDJPY","USDCHF","USDCAD","AUDUSD","NZDUSD",
 "EURGBP","EURJPY","EURCHF","EURCAD","EURAUD","EURNZD",
 "GBPJPY","GBPCHF","GBPCAD","GBPAUD","GBPNZD",
 "CHFJPY","CADJPY","AUDJPY","NZDJPY","AUDCAD","AUDCHF",
 "AUDNZD","NZDCAD","NZDCHF","CADCHF"
 };
 for(int i=0;i<28;i++)
 {
  gPairCodes[i]=codes[i];
  gBase[i]=CurrencyIndex(StringSubstr(codes[i],0,3));
  gQuote[i]=CurrencyIndex(StringSubstr(codes[i],3,3));
  gSymbols[i]="";gValid[i]=false;
 }
}
bool PairMetadataMatches(string symbol,int pair)
{
 if(SymbolInfoString(symbol,SYMBOL_CURRENCY_BASE)!=gCodes[gBase[pair]])return false;
 if(SymbolInfoString(symbol,SYMBOL_CURRENCY_PROFIT)!=gCodes[gQuote[pair]])return false;
 return true;
}
// Resolve broker prefixes/suffixes without adding unrelated symbols to Market Watch.
void ResolveSymbols()
{
 int best[28]={0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0};
 for(int p=0;p<28;p++){gSymbols[p]="";best[p]=-100000;}
 int total=SymbolsTotal(false);
 for(int j=0;j<total;j++)
 {
  string symbol=SymbolName(j,false);
  for(int p=0;p<28;p++)
  {
   int start=StringFind(symbol,gPairCodes[p]);
   if(start<0 || !PairMetadataMatches(symbol,p))continue;
   int score=100-StringLen(symbol)*2;
   if(symbol==gPairCodes[p])score+=500;
   if(InpPreferredSuffix!="" && symbol==gPairCodes[p]+InpPreferredSuffix)score+=700;
   if((bool)SymbolInfoInteger(symbol,SYMBOL_SELECT))score+=35;
   if(score>best[p]){best[p]=score;gSymbols[p]=symbol;}
  }
 }
 gAvailable=0;
 for(int p=0;p<28;p++)
 {
  if(gSymbols[p]=="")continue;
  if(SymbolSelect(gSymbols[p],true))gAvailable++;
  else gSymbols[p]="";
 }
}
// Return standardized closed-bar momentum. No future bar is referenced.
bool Momentum(string symbol,double &z,datetime &lastClosed)
{
 z=0.0;lastClosed=0;
 int look=MathMax(2,MathMin(96,InpLookbackBars));
 MqlRates r[];
 int got=CopyRates(symbol,InpTimeframe,1,look+1,r);
 if(got!=look+1)return false;
 double sum=0.0, sumSq=0.0;
 for(int i=1;i<got;i++)
 {
  if(r[i].close<=0 || r[i-1].close<=0)return false;
  double step=MathLog(r[i].close/r[i-1].close);
  sum+=step;sumSq+=step*step;
 }
 double variance=MathMax(0.0,sumSq/look-(sum/look)*(sum/look));
 double sd=MathSqrt(variance);
 // A zero-volatility flat series does not imply strength.
 if(sd<1.0e-10)return false;
 z=Limit(sum/(sd*MathSqrt((double)look)),-4.0,4.0);
 lastClosed=r[got-1].time;
 return MathIsValidNumber(z);
}
void Scan()
{
 gReady=0;gStale=0;gAnchor=0;
 double total[8];
 ArrayInitialize(total,0.0);
 ArrayInitialize(gCoverage,0);
 for(int p=0;p<28;p++){gValid[p]=false;gMom[p]=0.0;gDiff[p]=EMPTY_VALUE;}
 datetime closed[28];
 ArrayInitialize(closed,0);
 // Use the newest common completed-candle time, never an open candle.
 datetime anchor=0;
 for(int p=0;p<28;p++)
 {
  if(gSymbols[p]=="")continue;
  datetime t=0;double z=0.0;
  if(!Momentum(gSymbols[p],z,t))continue;
  gMom[p]=z;closed[p]=t;
 }
 // Prefer the most common closed-bar timestamp. A single broker outlier
 // must not make the other synchronized pairs appear unavailable.
 int bestCount=0;
 for(int a=0;a<28;a++)
 {
  if(closed[a]==0)continue;
  int n=0;
  for(int b=0;b<28;b++)if(closed[b]==closed[a])n++;
  if(n>bestCount || (n==bestCount && closed[a]>anchor))
   {bestCount=n;anchor=closed[a];}
 }
 gAnchor=anchor;
 for(int p=0;p<28;p++)
 {
  if(gSymbols[p]=="" || anchor<=0 || closed[p]!=anchor)continue;
  MqlTick tick;
  if(SymbolInfoTick(gSymbols[p],tick) && tick.time>0)
  {
   datetime now=TimeCurrent();
   if(now>tick.time && now-tick.time>MathMax(60,InpMaxQuoteAgeSeconds))gStale++;
  }
  gValid[p]=true;gReady++;
  total[gBase[p]]+=gMom[p];
  total[gQuote[p]]-=gMom[p];
  gCoverage[gBase[p]]++;
  gCoverage[gQuote[p]]++;
 }
 for(int i=0;i<8;i++)
 {
  gStrength[i]=gCoverage[i]>0
     ? Limit(50.0 + 15.0*total[i]/gCoverage[i],0.0,100.0)
     : EMPTY_VALUE;
 }
 for(int p=0;p<28;p++)
 {
  if(!gValid[p])continue;
  gDiff[p]=gStrength[gBase[p]]-gStrength[gQuote[p]];
 }
 gHasSnapshot=true;
 gLastUpdate=GetTickCount();
}
void Rectangle(string key,int x,int y,int w,int h,color bg,color outline)
{
 string name=gPrefix+key;
 if(ObjectFind(0,name)<0)ObjectCreate(0,name,OBJ_RECTANGLE_LABEL,0,0,0);
 ObjectSetInteger(0,name,OBJPROP_CORNER,CORNER_LEFT_UPPER);
 ObjectSetInteger(0,name,OBJPROP_XDISTANCE,x);
 ObjectSetInteger(0,name,OBJPROP_YDISTANCE,y);
 ObjectSetInteger(0,name,OBJPROP_XSIZE,MathMax(1,w));
 ObjectSetInteger(0,name,OBJPROP_YSIZE,MathMax(1,h));
 ObjectSetInteger(0,name,OBJPROP_BGCOLOR,bg);
 ObjectSetInteger(0,name,OBJPROP_COLOR,outline);
 ObjectSetInteger(0,name,OBJPROP_BORDER_TYPE,BORDER_FLAT);
 ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
 ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
}
void Label(string key,string value,int x,int y,int font,color col)
{
 string name=gPrefix+key;
 if(ObjectFind(0,name)<0)ObjectCreate(0,name,OBJ_LABEL,0,0,0);
 ObjectSetInteger(0,name,OBJPROP_CORNER,CORNER_LEFT_UPPER);
 ObjectSetInteger(0,name,OBJPROP_ANCHOR,ANCHOR_LEFT_UPPER);
 ObjectSetInteger(0,name,OBJPROP_XDISTANCE,x);
 ObjectSetInteger(0,name,OBJPROP_YDISTANCE,y);
 ObjectSetInteger(0,name,OBJPROP_FONTSIZE,font);
 ObjectSetInteger(0,name,OBJPROP_COLOR,col);
 ObjectSetString(0,name,OBJPROP_FONT,"Arial");
 ObjectSetString(0,name,OBJPROP_TEXT,value);
 ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
 ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
}
void Button(string key,string value,int x,int y,int w,color bg)
{
 string name=gPrefix+key;
 if(ObjectFind(0,name)<0)ObjectCreate(0,name,OBJ_BUTTON,0,0,0);
 ObjectSetInteger(0,name,OBJPROP_CORNER,CORNER_LEFT_UPPER);
 ObjectSetInteger(0,name,OBJPROP_XDISTANCE,x);
 ObjectSetInteger(0,name,OBJPROP_YDISTANCE,y);
 ObjectSetInteger(0,name,OBJPROP_XSIZE,w);
 ObjectSetInteger(0,name,OBJPROP_YSIZE,27);
 ObjectSetInteger(0,name,OBJPROP_BGCOLOR,bg);
 ObjectSetInteger(0,name,OBJPROP_COLOR,C'225,237,248');
 ObjectSetInteger(0,name,OBJPROP_FONTSIZE,9);
 ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
 ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
 ObjectSetString(0,name,OBJPROP_TEXT,value);
}
void Draw()
{
 long width=ChartGetInteger(0,CHART_WIDTH_IN_PIXELS);
 long height=ChartGetInteger(0,CHART_HEIGHT_IN_PIXELS);
 if(width<540 || height<548)
 {
  if(!gSmallMode){ObjectsDeleteAll(0,gPrefix,0,-1);gSmallMode=true;}
  Rectangle("main",10,10,MathMax(100,(int)width-20),74,C'10,22,42',C'24,182,218');
  Label("small","CURRENCY STRENGTH FREE  |  Enlarge chart to view dashboard",24,36,10,C'222,237,251');
  ChartRedraw(0);
  return;
 }
 if(gSmallMode){ObjectsDeleteAll(0,gPrefix,0,-1);gSmallMode=false;}
 ObjectDelete(0,gPrefix+"small");
 int W=MathMin(1320,(int)width-30),H=MathMin(595,(int)height-28);
 int x=12,y=12,side=(int)(W*0.33),right=W-side-38;
 int rowHeight=26;
 Rectangle("main",x,y,W,H,C'8,20,39',C'28,175,212');
 Rectangle("topstripe",x+3,y+3,W-6,4,C'35,211,230',C'35,211,230');
 Rectangle("corner_accent",x+W-94,y+3,91,4,C'173,148,255',C'173,148,255');
 Label("title","CURRENCY STRENGTH  |  FREE MT4",x+20,y+15,15,C'233,244,254');
 Label("sub","8 major currencies  /  up to 28 FX pairs  /  completed candles",x+20,y+42,9,C'146,175,202');
 string status=(gReady>=MathMax(1,InpMinimumPairs)?"READY":"PARTIAL DATA");
 if(!gHasSnapshot || gReady==0)status="LOADING HISTORY";
 Label("status",status+"  "+IntegerToString(gReady)+"/"+IntegerToString(gAvailable)+" aligned | "+IntegerToString(gAvailable)+"/28 found",
       x+20,y+69,11,gReady>=InpMinimumPairs ? C'56,219,166' : C'255,194,100');
 string ts=gAnchor>0?TimeToString(gAnchor,TIME_DATE|TIME_MINUTES):"--";
 Label("clock","Source candle: "+ts+"  |  "+EnumToString(InpTimeframe),
       x+20,y+94,9,C'159,188,216');
 if(gStale>0)
   Label("stale","Quotes aged on "+IntegerToString(gStale)+" pairs - historical context only",
     x+20,y+113,9,C'255,193,103');
 else ObjectDelete(0,gPrefix+"stale");
 int lx=x+18,ly=y+140;
 Rectangle("left",lx,ly,side-20,H-193,C'12,33,59',C'27,65,92');
 Label("curtitle","CURRENCY STRENGTH",lx+14,ly+13,11,C'227,241,250');
 int order[8]={0,0,0,0,0,0,0,0};for(int i=0;i<8;i++)order[i]=i;
 for(int a=0;a<8;a++)for(int b=a+1;b<8;b++)
 {
  double av=gStrength[order[a]],bv=gStrength[order[b]];
  if(av==EMPTY_VALUE)av=-1.0;if(bv==EMPTY_VALUE)bv=-1.0;
  if(bv>av){int t=order[a];order[a]=order[b];order[b]=t;}
 }
 int barMax=side-110;if(barMax<75)barMax=75;
 for(int r=0;r<8;r++)
 {
  int i=order[r],ry=ly+47+r*rowHeight;
  double val=gStrength[i]; if(val==EMPTY_VALUE)val=0;
  Label("cc"+IntegerToString(r),gCodes[i],lx+12,ry,10,gCurrencyColors[i]);
  Rectangle("bt"+IntegerToString(r),lx+60,ry+2,barMax,10,C'27,53,76',C'27,53,76');
  Rectangle("bf"+IntegerToString(r),lx+60,ry+2,MathMax(1,(int)MathRound(val/100.0*barMax)),10,gCurrencyColors[i],gCurrencyColors[i]);
  Label("bn"+IntegerToString(r),gCoverage[i]>0?DoubleToString(gStrength[i],1):"--",
    lx+barMax+68,ry,9,C'224,236,245');
 }
 Label("strengthnote","Normalized model score (not win probability)",lx+12,ly+266,8,C'152,176,204');
 int rx=lx+side-7, rw=right,ry=ly;
 Rectangle("right",rx,ry,rw,H-193,C'12,33,59',C'27,65,92');
 bool wide=(rw>=680 && H>=500);
 int dataWidth=wide ? rw-278 : rw-16;
 if(wide)
 {
  int sx=rx+rw-266;
  Rectangle("context_card",sx,ry+45,251,H-340,C'12,28,49',C'39,96,120');
  Rectangle("context_light",sx,ry+45,4,H-240,C'74,224,175',C'74,224,175');
  Label("context_title","MARKET DATA QUALITY",sx+14,ry+60,10,C'232,240,251');
  Label("context_pairs","Aligned pairs",sx+14,ry+95,9,C'149,177,206');
  Label("context_count",IntegerToString(gReady)+" / "+IntegerToString(gAvailable),sx+14,ry+114,14,C'74,224,175');
  Label("context_method","READING THE SCORE",sx+14,ry+159,9,C'255,188,87');
  Label("context_help1","Relative momentum, not win",sx+14,ry+181,9,C'179,199,221');
  Label("context_help2","probability or entry signal.",sx+14,ry+200,9,C'179,199,221');
 }
 Label("pairtitle","PAIR RANKING  |  relative strength gap",rx+13,ry+13,11,C'223,240,254');
 int readyOrder[28]={0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0};for(int i=0;i<28;i++)readyOrder[i]=i;
 for(int a=0;a<28;a++)for(int b=a+1;b<28;b++)
 {
  double av=gValid[readyOrder[a]] ? MathAbs(gDiff[readyOrder[a]]) : -1.0;
  double bv=gValid[readyOrder[b]] ? MathAbs(gDiff[readyOrder[b]]) : -1.0;
  if(bv>av){int t=readyOrder[a];readyOrder[a]=readyOrder[b];readyOrder[b]=t;}
 }
 int rows=(H-309)/25;
 rows=MathMax(4,MathMin(12,rows));
 int pages=(28+rows-1)/rows;
 if(gPage>=pages)gPage=0;
 for(int r=0;r<rows;r++)
 {
  int rank=gPage*rows+r;
  if(rank>=28)
  {
   Label("pc"+IntegerToString(r),"",rx+17,ry+49+r*25,10,C'227,238,251');
   Label("pd"+IntegerToString(r),"",rx+133,ry+49+r*25,10,C'227,238,251');
   Label("pb"+IntegerToString(r),"",rx+217,ry+49+r*25,9,C'227,238,251');
   continue;
  }
  int p=readyOrder[rank];
  int pr=ry+49+r*25;
  if((r%2)==0)Rectangle("pr"+IntegerToString(r),rx+8,pr-3,dataWidth,23,C'15,43,70',C'15,43,70');
  Label("pc"+IntegerToString(r),gPairCodes[p],rx+17,pr,10,C'227,238,251');
  if(gValid[p])
  {
   Label("pd"+IntegerToString(r),StringFormat("%+.1f",gDiff[p]),rx+133,pr,10,
      gDiff[p]>=0 ? C'62,218,174' : C'255,116,146');
   string bias=gDiff[p]>=0 ? "BASE stronger" : "QUOTE stronger";
   Label("pb"+IntegerToString(r),bias,rx+217,pr,9,C'176,199,219');
  }
  else Label("pd"+IntegerToString(r),"DATA GAP",rx+133,pr,9,C'246,187,97');
 }
 Button("prev","< Prev",rx+15,ry+H-230,75,C'26,74,109');
 Button("next","Next >",rx+rw-95,ry+H-230,75,C'26,74,109');
 Label("page","Page "+IntegerToString(gPage+1)+"/"+IntegerToString(pages),
    rx+(rw/2)-26,ry+H-224,9,C'203,225,241');
 Label("footer","No orders | No forecasts | Broker data and history may vary",
    x+20,y+H-36,9,C'143,171,194');
 ChartRedraw(0);
}
void WriteCurrentBuffers(int rates_total)
{
 if(rates_total<1)return;
 int idx=rates_total-1;
 bEUR[idx]=gStrength[0];bUSD[idx]=gStrength[1];
 bGBP[idx]=gStrength[2];bJPY[idx]=gStrength[3];
 bCHF[idx]=gStrength[4];bAUD[idx]=gStrength[5];
 bCAD[idx]=gStrength[6];bNZD[idx]=gStrength[7];
}
void Refresh()
{
 Scan();Draw();
}
int OnInit()
{
 SetupPairs();
 if(InpLookbackBars<2 || InpLookbackBars>96 || InpMinimumPairs<1 || InpMinimumPairs>28)
   {Print("Invalid input bounds");return INIT_PARAMETERS_INCORRECT;}
 SetIndexBuffer(0,bEUR,INDICATOR_DATA);SetIndexBuffer(1,bUSD,INDICATOR_DATA);
 SetIndexBuffer(2,bGBP,INDICATOR_DATA);SetIndexBuffer(3,bJPY,INDICATOR_DATA);
 SetIndexBuffer(4,bCHF,INDICATOR_DATA);SetIndexBuffer(5,bAUD,INDICATOR_DATA);
 SetIndexBuffer(6,bCAD,INDICATOR_DATA);SetIndexBuffer(7,bNZD,INDICATOR_DATA);
 for(int i=0;i<8;i++)
 {
  SetIndexStyle(i,DRAW_NONE);
  SetIndexLabel(i,gCodes[i]+" relative strength");
  SetIndexEmptyValue(i,EMPTY_VALUE);
 }
 IndicatorShortName("Currency Strength Free MT4");
 gPrefix="CSFREE_"+IntegerToString((long)ChartID())+"_";
 ResolveSymbols();
 Print("CSFREE symbols resolved: ",gAvailable," of 28");
 EventSetTimer(MathMax(2,MathMin(60,InpRefreshSeconds)));
 Refresh();
 return INIT_SUCCEEDED;
}
void OnDeinit(const int reason)
{
 EventKillTimer();
 ObjectsDeleteAll(0,gPrefix,0,-1);
 ChartRedraw(0);
}
int OnCalculate(const int rates_total,const int prev_calculated,
 const datetime &time[],const double &open[],const double &high[],
 const double &low[],const double &close[],const long &tick_volume[],
 const long &volume[],const int &spread[])
{
 ulong now=GetTickCount();
 if(gLastUpdate==0 || now-gLastUpdate>=(ulong)MathMax(2,InpRefreshSeconds)*1000)
    Refresh();
 WriteCurrentBuffers(rates_total);
 return rates_total;
}
void OnTimer(){Refresh();}
void OnChartEvent(const int id,const long &lparam,const double &dparam,const string &sparam)
{
 if(id==CHARTEVENT_OBJECT_CLICK && (sparam==gPrefix+"prev" || sparam==gPrefix+"next"))
 {
  if(sparam==gPrefix+"next")gPage++;else gPage--;
  int h=(int)ChartGetInteger(0,CHART_HEIGHT_IN_PIXELS);
  int rows=MathMax(4,MathMin(12,(MathMin(595,h-28)-249)/25));
  int pages=(28+rows-1)/rows;
  gPage=((gPage%pages)+pages)%pages;
  Draw();
 }
 if(id==CHARTEVENT_CHART_CHANGE)Draw();
}
