#include "lib/StdInc.h"
#include <execinfo.h>
#include <signal.h>
#include <unistd.h>
#include "lib/networkPacks/ArtifactLocation.h"
#include "lib/GameLibrary.h"
#include "lib/modding/ModManager.h"
#include "lib/modding/ModSnapshot.h"
#include "lib/StartInfo.h"
#include "lib/spells/CSpell.h"
#include "lib/spells/Problem.h"
#include "lib/battle/actions/BattleActionType.h"
#include "server/processors/NewTurnProcessor.h"
#include <sstream>
#include "lib/IGameSettings.h"
#include "lib/json/JsonNode.h"
#include "lib/entities/hero/CHero.h"
#include "lib/LoadProgress.h"
#include "lib/gameState/CGameState.h"
#include "lib/mapping/CMap.h"
#include "lib/mapping/CMapService.h"
#include "lib/rmg/CMapGenOptions.h"
#include "lib/modding/IdentifierStorage.h"
#include "lib/mapObjects/CGHeroInstance.h"
#include "lib/mapObjects/CGTownInstance.h"
#include "lib/mapObjects/army/CStackInstance.h"
#include "lib/CCreatureHandler.h"
#include "lib/CPlayerState.h"
#include "lib/CStack.h"
#include "lib/battle/CUnitState.h"
#include "lib/battle/BattleInfo.h"
#include "lib/battle/BattleAction.h"
#include "lib/battle/BattleLayout.h"
#include "lib/networkPacks/PacksForClient.h"
#include "lib/networkPacks/PacksForClientBattle.h"
#include "lib/callback/GameRandomizer.h"
#include "server/CGameHandler.h"
#include "server/IGameServer.h"
#include "server/battles/BattleProcessor.h"
#include <iostream>
#include "lib/callback/AIFactory.h"
#include "lib/callback/CBattleGameInterface.h"
#include "lib/callback/CBattleCallback.h"
#include "lib/callback/IClient.h"
#include "lib/networkPacks/PacksForServer.h"
#include "lib/battle/BattleStateInfoForRetreat.h"
#include "vcmi/Environment.h"
#include <deque>
struct TestEnvironment final: Environment {
 CGameState &gs; explicit TestEnvironment(CGameState &g):gs(g){}
 const Services *services() const override {return LIBRARY;}
 const BattleCb *battle(const BattleID &id) const override {return gs.getBattle(id);}
 const GameCb *game() const override {return &gs;}
};
struct ClientBridge final: IClient {
 std::deque<std::pair<PlayerColor,BattleAction>> pending;
 int sendRequest(const CPackForServer &p,PlayerColor pc,bool) override {
  auto *a=dynamic_cast<const MakeAction*>(&p); if(!a)throw std::runtime_error("unexpected request type");pending.emplace_back(pc,a->ba);return 1;
 }
 std::optional<BattleAction> makeSurrenderRetreatDecision(PlayerColor,const BattleID &,const BattleStateInfoForRetreat &) override {return std::nullopt;}
};
struct Server : IGameServer {
bool canSaveGame() const override { return false; }
 std::shared_ptr<CGameState> gs; EServerState state=EServerState::GAMEPLAY;
 int actions=0,results=0,rounds=0,accepted=0,applied=0,catapult=0; std::map<int,int> casts; BattleSide winner=BattleSide::NONE; std::vector<std::string> logs; std::optional<BattleAction> current; std::vector<BattleAction> completed;
 void setState(EServerState s) override {state=s;} EServerState getState() const override {return state;}
 bool isPlayerHost(const PlayerColor&) const override {return true;} bool hasPlayerAt(PlayerColor,GameConnectionID) const override{return true;} bool hasBothPlayersAtSameConnection(PlayerColor,PlayerColor) const override{return true;}
 void sendPack(CPackForClient&,GameConnectionID) override{}
 void applyPack(CPackForClient& p) override {
  if(auto *a=dynamic_cast<StartAction*>(&p))current=a->ba; if(dynamic_cast<EndAction*>(&p)&&current){completed.push_back(*current);current.reset();}
  if(dynamic_cast<CatapultAttack*>(&p))++catapult;
  if(dynamic_cast<BattleResultAccepted*>(&p))++accepted;
  if(dynamic_cast<BattleResultsApplied*>(&p))++applied;
  if(dynamic_cast<BattleNextRound*>(&p))++rounds;
  if(auto *r=dynamic_cast<BattleResult*>(&p)){++results;winner=r->winner;std::cout<<"RESULT "<<int(winner)<<"\n";}
  if(auto *m=dynamic_cast<BattleLogMessage*>(&p))for(auto&l:m->lines){auto s=l.toString(LIBRARY->staticTexts());logs.push_back(s);std::cout<<"BATTLE_LOG "<<s<<"\n";}
  if(auto *c=dynamic_cast<BattleSpellCast*>(&p)){++casts[c->spellID.getNum()];std::cout<<"CAST "<<c->spellID.getNum()<<" caster "<<c->casterStack<<"\n";}
  gs->apply(p);
 }
};
int id(std::string t,std::string n){return LIBRARY->identifiers()->getIdentifier("game",t,n).value();}
void require(bool b,const std::string& n){std::cout<<(b?"PASS ":"FAIL ")<<n<<std::endl;if(!b)throw std::runtime_error(n);}
int runScenario(int argc,char**argv){
 try{
 int seed=argc>1?std::stoi(argv[1]):1337; std::string mode=argc>2?argv[2]:"map";
 Server s; s.gs=std::make_shared<CGameState>(); s.gs->preInit(LIBRARY); GameRandomizer rng(*s.gs);rng.setSeed(seed);
 StartInfo si;si.mode=EStartMode::NEW_GAME;si.difficulty=std::getenv("QA_EXPERT")?4:0;auto o=std::make_shared<CMapGenOptions>();si.mapGenOptions=o;
 o->setWidth(36);o->setHeight(36);o->setLevels(1);o->setHumanOrCpuPlayerCount(2);o->setCompOnlyPlayerCount(0);o->setCompOnlyTeamCount(0);o->setTeamCount(0);o->setWaterContent(EWaterContent::NONE);o->setMonsterStrength(EMonsterStrength::GLOBAL_NORMAL);
 for(int i=0;i<2;i++){PlayerColor pc(i); auto f=FactionID(id("faction",i?"core:castle":"core:fortress"));o->setStartingTownForPlayer(pc,f);o->setPlayerTypeForStandardPlayer(pc,EPlayerType::HUMAN);auto &p=si.playerInfos[pc];p.color=pc;p.castle=f;p.hero=HeroTypeID::RANDOM;p.bonus=PlayerStartingBonus::GOLD;p.name="QA";p.connectedPlayerIDs.insert(PlayerConnectionID(i));}
 std::cout<<"SEED "<<seed<<" templates "<<o->getPossibleTemplates().size()<<std::endl;
 if(auto *path=std::getenv("QA_MAP")){si.mapGenOptions.reset();si.mapname=path;} CMapService ms;Load::ProgressAccumulator progress;s.gs->init(&ms,&si,rng,progress,mode=="map");
 auto &m=s.gs->getMap(); JsonNode expSetting;expSetting.Bool()=true;m.overrideGameSetting(EGameSettings::MODULE_STACK_EXPERIENCE,expSetting);std::cout<<"MAP "<<m.width<<"x"<<m.height<<" objects "<<m.objects.size()<<std::endl;
 CGHeroInstance *heroes[2]={}; CGTownInstance *towns[2]={};int dwellings=0;
 for(auto &p:m.objects)if(p){if(auto*h=dynamic_cast<CGHeroInstance*>(p.get());h&&h->getOwner().isValidPlayer()&&h->getOwner().getNum()<2)heroes[h->getOwner().getNum()]=h;if(auto*t=dynamic_cast<CGTownInstance*>(p.get());t&&t->getOwner().isValidPlayer()&&t->getOwner().getNum()<2)towns[t->getOwner().getNum()]=t;if(p->ID==Obj::CREATURE_GENERATOR1)++dwellings;}
 require(heroes[0]&&heroes[1]&&towns[0]&&towns[1],"RMG populated both towns and heroes");std::cout<<"DWELLINGS "<<dwellings<<std::endl;for(auto*h:heroes)std::cout<<"HERO "<<h->getHeroType()->getJsonKey()<<std::endl;
 if(mode=="map")return 0;
 CGameHandler gh(s,s.gs);gh.randomizer->setSeed(seed);
 for(auto*h:heroes)h->clearSlots();
 auto a=CreatureID(id("creature",argc>3?argv[3]:"core:fireDragonFly"));
 auto d=CreatureID(id("creature",argc>4?argv[4]:"core:pikeman"));
 heroes[0]->setCreature(SlotID(0),a,argc>5?std::stoi(argv[5]):10);heroes[1]->setCreature(SlotID(0),d,argc>6?std::stoi(argv[6]):50);
 if(std::getenv("QA_MULTI")){heroes[0]->setCreature(SlotID(1),CreatureID(id("creature","core:archer")),30);heroes[1]->setCreature(SlotID(1),CreatureID(id("creature","core:pikeman")),40);}
 if(auto *r=std::getenv("QA_RANK")){int rank=std::stoi(r);for(auto*h:heroes){auto *st=h->getStackPtr(SlotID(0));if(rank)st->giveTotalStackExperience(st->getExperienceForRank(rank)*st->getCount());std::cout<<"RANK "<<st->getExpRank()<<std::endl;require(st->getExpRank()==rank,"requested rank");}}
 if(std::getenv("QA_SIEGE")){for(auto b:{BuildingID::FORT,BuildingID::CITADEL,BuildingID::CASTLE})towns[1]->addBuilding(BuildingID(b));gh.startBattle(heroes[0],heroes[1],towns[1]->visitablePos(),heroes[0],heroes[1],BattleLayout::createDefaultLayout(*s.gs,heroes[0],heroes[1]),towns[1]);}else gh.startBattle(heroes[0],heroes[1]);require(!s.gs->currentBattles.empty(),"real battle start");auto*b=s.gs->currentBattles.front().get();
 ClientBridge bridge;auto env=std::make_shared<TestEnvironment>(*s.gs);std::shared_ptr<CBattleCallback> cb[2];std::shared_ptr<CBattleGameInterface> ai[2];auto bid=b->getBattleID();
 for(int k=0;k<2;k++){cb[k]=std::make_shared<CBattleCallback>(PlayerColor(k),&bridge);cb[k]->onBattleStarted(b);ai[k]=AIFactory::createBattleAI("BattleAI");ai[k]->initBattleInterface(env,cb[k]);ai[k]->battleStart(bid,heroes[0],heroes[1],heroes[0]->visitablePos(),heroes[0],heroes[1],BattleSide(k),false);}
 int cameraTurns=0,cameraActions=0,cameraDefends=0;bool tacticsStarted=false;std::map<int,int> actionTypes; int steps=0;auto started=std::chrono::steady_clock::now();
 for(;steps<500&&!s.results&&!s.gs->currentBattles.empty();++steps){
  b=s.gs->currentBattles.front().get();auto *u=b->getStack(b->activeStack);bool isCamera=u&&u->creatureId()==a;auto unitID=u?u->unitId():99999; int round=b->getRound();
  if(bridge.pending.empty()){
   if(b->tacticDistance){require(!tacticsStarted,"AI tactics produced request");tacticsStarted=true;ai[int(b->tacticsSide)]->yourTacticPhase(bid,b->tacticDistance);}
   else {require(u!=nullptr,"active stack present");auto p=b->battleGetOwner(u);require(p.isValidPlayer()&&p.getNum()<2,"active side");if(isCamera)++cameraTurns;std::cout<<"AI_DECIDE "<<round<<" "<<unitID<<" "<<u->creatureId().toCreature()->getJsonKey()<<std::endl;ai[p.getNum()]->activeStack(bid,u);}
  }
  require(!bridge.pending.empty(),"AI returned an action");auto [player,x]=bridge.pending.front();bridge.pending.pop_front();
  std::cout<<"AI_ACTION "<<int(x.actionType)<<" "<<x.stackNumber<<" round "<<round<<std::endl;
  spells::detail::ProblemImpl problem;auto *type=BattleActionType::find(x);if(!type||!type->validate(*s.gs,*b,x,problem)){std::vector<std::string> msgs;problem.getAll(msgs);for(auto &m:msgs)std::cout<<"INVALID_REASON "<<m<<std::endl;throw std::runtime_error("AI action invalid");}
  if(isCamera&&x.stackNumber==unitID){++cameraActions;if(x.actionType==BattleActionID::DEFEND)++cameraDefends;}
  ++actionTypes[int(x.actionType)];s.completed.clear();require(gh.battles->makePlayerBattleAction(bid,player,x),"server accepted AI action");++s.actions;
  if(!s.gs->currentBattles.empty()&&!s.results){for(auto &act:s.completed)for(auto &a:ai)a->actionFinished(bid,act);}
 }
 std::cout<<"AI_SUMMARY actions "<<s.actions<<" results "<<s.results<<" applied "<<s.applied<<" rounds "<<s.rounds<<" cameraTurns "<<cameraTurns<<" cameraActions "<<cameraActions<<" cameraDefends "<<cameraDefends<<" berserk "<<s.casts[59]<<" weakness "<<s.casts[45]<<" ms "<<std::chrono::duration_cast<std::chrono::milliseconds>(std::chrono::steady_clock::now()-started).count()<<std::endl;
 require(s.results==1&&s.applied==1&&s.gs->currentBattles.empty(),"complete AI battle");return 0;

 }catch(const std::exception&e){std::cerr<<"EXCEPTION "<<e.what()<<std::endl;return 1;}
}

void crashTrace(int sig){void * buf[80];int n=backtrace(buf,80);backtrace_symbols_fd(buf,n,2);_exit(128+sig);}
int main(int argc,char**argv){signal(SIGSEGV,crashTrace);initializeBaseFilesystem(false);auto lib=std::make_unique<GameLibrary>();ModManager mods;lib->initializeFilesystem(mods.createSnapshot());setGameLibrary(std::move(lib));const_cast<GameLibrary*>(LIBRARY)->initializeLibrary(); if(argc>1&&std::string(argv[1])=="batch"){std::string line;int failures=0;while(std::getline(std::cin,line)){std::istringstream in(line);std::vector<std::string> args={"integration"};std::string token;while(in>>token)args.push_back(token);if(args.size()<3)continue;std::vector<char*> av;for(auto&x:args)av.push_back(x.data());std::cout<<"CASE "<<line<<std::endl;int rc=runScenario(av.size(),av.data());failures+=rc!=0;std::cout<<"CASE_END "<<line<<" "<<rc<<std::endl;}return failures?1:0;}return runScenario(argc,argv);}
